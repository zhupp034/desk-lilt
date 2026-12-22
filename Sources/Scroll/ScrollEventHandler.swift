import AppKit
import DeskLiltCore
import DeskLiltSystem
import QuartzCore

@MainActor
package final class ScrollEventHandler {
    private var cachedSettings: ScrollSettings
    private let eventSource = CGEventSource(stateID: .hidSystemState)
    private var smoothTimer: DispatchSourceTimer?
    private var engine = SmoothScrollEngine()
    private var lastFrameTimestamp: Double?
    private var cachedFrontmostBundleID: String?
    private var lastHoveredLookupTime: Double = 0
    private var lastHoveredLookupLocation: CGPoint = .zero
    private var lastHoveredBundleID: String?
    private var pidBundleIDCache: [pid_t: String] = [:]

    package init(settings: ScrollSettings) {
        cachedSettings = settings
        cachedFrontmostBundleID = ApplicationCatalog.frontmostApplication?.bundleIdentifier
    }

    package func update(_ settings: ScrollSettings) {
        cachedSettings = settings
        lastHoveredLookupTime = 0
        if !settings.isEnabled || !settings.smoothScrolling { reset() }
    }

    package func reset() {
        stopSmoothTimer()
        engine.reset()
        lastHoveredLookupTime = 0
    }

    package func recordActivation(pid: pid_t, bundleID: String?) {
        cachedFrontmostBundleID = bundleID
        lastHoveredLookupTime = 0
        pidBundleIDCache[pid] = bundleID
    }

    package func consume(_ event: CGEvent) -> Bool {
        let flags = event.flags
        let location = event.location
        var original = ScrollEventSnapshot(
            userData: event.getIntegerValueField(.eventSourceUserData),
            isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0,
            scrollPhase: event.getIntegerValueField(.scrollWheelEventScrollPhase),
            momentumPhase: event.getIntegerValueField(.scrollWheelEventMomentumPhase),
            deltaAxis1: event.getIntegerValueField(.scrollWheelEventDeltaAxis1),
            deltaAxis2: event.getIntegerValueField(.scrollWheelEventDeltaAxis2),
            pointDeltaAxis1: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1),
            pointDeltaAxis2: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2),
            fixedPtDeltaAxis1: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
            fixedPtDeltaAxis2: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2),
            hasZoomModifier: flags.contains(.maskCommand) || flags.contains(.maskControl),
            hasShiftModifier: flags.contains(.maskShift),
            frontmostBundleID: nil
        )
        original.frontmostBundleID = resolveTargetBundleID(
            at: location, excludedBundleIDs: cachedSettings.excludedBundleIDs
        )
        switch ScrollClassifier.classify(event: original, settings: cachedSettings) {
        case .passThrough:
            return false
        case let .smoothConsume(deltaX, deltaY):
            engine.enqueue(
                deltaX: deltaX, deltaY: deltaY, timestamp: CACurrentMediaTime(), settings: cachedSettings
            )
            startSmoothTimerIfNeeded()
            return true
        case let .reverseInPlace(flipVertical, flipHorizontal):
            if flipVertical {
                event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: negateInt64(original.deltaAxis1))
                event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: negateInt64(original.pointDeltaAxis1))
                event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -original.fixedPtDeltaAxis1)
            }
            if flipHorizontal {
                event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: negateInt64(original.deltaAxis2))
                event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: negateInt64(original.pointDeltaAxis2))
                event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: -original.fixedPtDeltaAxis2)
            }
            return false
        }
    }

    /// Resolves the app under the pointer when an exclusion list is active so hover-scrolling
    /// an inactive background window still honors per-app exclusions.
    private func resolveTargetBundleID(
        at location: CGPoint,
        excludedBundleIDs: Set<String>
    ) -> String? {
        guard !excludedBundleIDs.isEmpty else {
            return cachedFrontmostBundleID
        }

        let now = CACurrentMediaTime()
        if (now - lastHoveredLookupTime) < 0.15,
           abs(location.x - lastHoveredLookupLocation.x) < 12,
           abs(location.y - lastHoveredLookupLocation.y) < 12
        {
            return lastHoveredBundleID ?? cachedFrontmostBundleID
        }

        lastHoveredLookupTime = now
        lastHoveredLookupLocation = location
        lastHoveredBundleID = hoveredWindowBundleID(at: location)
        return lastHoveredBundleID ?? cachedFrontmostBundleID
    }

    private func hoveredWindowBundleID(at location: CGPoint) -> String? {
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return nil
        }

        let selfPID = ProcessInfo.processInfo.processIdentifier
        for info in windowList {
            guard let layer = info[kCGWindowLayer as String] as? Int,
                  layer >= 0, layer < 20
            else {
                continue
            }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha <= 0.01 {
                continue
            }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.contains(location)
            else {
                continue
            }
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID != selfPID
            else {
                continue
            }
            if let cached = pidBundleIDCache[ownerPID] {
                return cached
            }
            if let bundleID = ApplicationCatalog.bundleIdentifier(for: ownerPID) {
                if pidBundleIDCache.count > 64 {
                    pidBundleIDCache.removeAll(keepingCapacity: true)
                }
                pidBundleIDCache[ownerPID] = bundleID
                return bundleID
            }
        }
        return nil
    }

    private func startSmoothTimerIfNeeded() {
        guard smoothTimer == nil else { return }
        // Seed one 120Hz frame behind now so the immediate first tick emits a real displacement.
        lastFrameTimestamp = CACurrentMediaTime() - (1.0 / 120.0)

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: .nanoseconds(8_333_333), leeway: .microseconds(500))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.tickSmoothFrame()
            }
        }
        smoothTimer = timer
        timer.resume()
    }

    private func stopSmoothTimer() {
        smoothTimer?.cancel()
        smoothTimer = nil
        lastFrameTimestamp = nil
    }

    private func tickSmoothFrame() {
        let now = CACurrentMediaTime()
        let dt = now - (lastFrameTimestamp ?? now)
        lastFrameTimestamp = now

        let settings = cachedSettings
        guard settings.isEnabled && settings.smoothScrolling else {
            stopSmoothTimer()
            engine.reset()
            return
        }

        if let frame = engine.step(dt: dt, durationSeconds: settings.durationSeconds) {
            emitSmoothEvent(dx: frame.dx, dy: frame.dy)
        }

        if !engine.isActive {
            stopSmoothTimer()
        }
    }

    private func emitSmoothEvent(dx: Int64, dy: Int64) {
        let wheel1 = Int32(clamping: dy)
        let wheel2 = Int32(clamping: dx)
        guard let synthetic = CGEvent(
            scrollWheelEvent2Source: eventSource,
            units: .pixel,
            wheelCount: 2,
            wheel1: wheel1,
            wheel2: wheel2,
            wheel3: 0
        ) else {
            return
        }

        synthetic.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        synthetic.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(wheel1))
        synthetic.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(wheel2))
        synthetic.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: Double(wheel1) / 10.0)
        synthetic.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: Double(wheel2) / 10.0)
        synthetic.setIntegerValueField(.eventSourceUserData, value: ScrollClassifier.syntheticEventTag)

        // Strip Shift because Shift+vertical has already been mapped to explicit horizontal travel.
        var flags = synthetic.flags
        flags.remove(.maskShift)
        synthetic.flags = flags

        synthetic.post(tap: .cgSessionEventTap)
    }
}

private func negateInt64(_ value: Int64) -> Int64 {
    value == .min ? .max : -value
}
