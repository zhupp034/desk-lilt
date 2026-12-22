import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import MacScrollHelperCore
import QuartzCore

private enum TapDecision: Sendable {
    case passThrough
    case consume
    case reverseInPlace(flipVertical: Bool, flipHorizontal: Bool, snapshot: ScrollEventSnapshot)
}

@MainActor
final class EventTapController {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var smoothTimer: DispatchSourceTimer?
    private var permissionTimer: Timer?
    private var engine = SmoothScrollEngine()
    private var lastFrameTimestamp: Double?
    private var eventSource: CGEventSource?

    private let settingsProvider: () -> ScrollSettings
    var onStatusChange: ((Bool, Bool) -> Void)?

    private(set) var isTrusted: Bool = false
    private(set) var isTapActive: Bool = false

    init(settingsProvider: @escaping () -> ScrollSettings) {
        self.settingsProvider = settingsProvider
        self.eventSource = CGEventSource(stateID: .hidSystemState)
    }

    func start() {
        refreshPermissionAndTap(prompt: false)
        startPermissionWatcherIfNeeded()
    }

    func stop() {
        permissionTimer?.invalidate()
        permissionTimer = nil
        stopSmoothTimer()
        engine.reset()
        tearDownTap()
    }

    func requestPermissionAndOpenSettings() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        startPermissionWatcherIfNeeded()
        refreshPermissionAndTap(prompt: false)
    }

    func refreshPermissionAndTap(prompt: Bool) {
        let trusted: Bool
        if prompt {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            trusted = AXIsProcessTrustedWithOptions(options)
        } else {
            trusted = AXIsProcessTrusted()
        }

        isTrusted = trusted
        if trusted {
            if eventTap == nil {
                installTap()
            } else if let tap = eventTap, !CGEvent.tapIsEnabled(tap: tap) {
                CGEvent.tapEnable(tap: tap, enable: true)
                isTapActive = true
            }
            permissionTimer?.invalidate()
            permissionTimer = nil
        } else {
            stopSmoothTimer()
            engine.reset()
            tearDownTap()
            startPermissionWatcherIfNeeded()
        }

        onStatusChange?(isTrusted, isTapActive)
    }

    func settingsUpdated(_ settings: ScrollSettings) {
        if !settings.isEnabled || !settings.smoothScrolling {
            stopSmoothTimer()
            engine.reset()
        }
    }

    private func startPermissionWatcherIfNeeded() {
        guard permissionTimer == nil, !isTrusted else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshPermissionAndTap(prompt: false)
            }
        }
    }

    private func installTap() {
        tearDownTap()
        let mask = CGEventMask(1) << CGEventType.scrollWheel.rawValue
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let controller = Unmanaged<EventTapController>.fromOpaque(userInfo).takeUnretainedValue()

                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    MainActor.assumeIsolated {
                        controller.handleTapDisabled()
                    }
                    return Unmanaged.passUnretained(event)
                }

                guard type == .scrollWheel else {
                    return Unmanaged.passUnretained(event)
                }

                let flags = event.flags
                let snapshot = ScrollEventSnapshot(
                    userData: event.getIntegerValueField(.eventSourceUserData),
                    isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0,
                    scrollPhase: event.getIntegerValueField(.scrollWheelEventScrollPhase),
                    momentumPhase: event.getIntegerValueField(.scrollWheelEventMomentumPhase),
                    deltaAxis1: event.getIntegerValueField(.scrollWheelEventDeltaAxis1),
                    deltaAxis2: event.getIntegerValueField(.scrollWheelEventDeltaAxis2),
                    pointDeltaAxis1: event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1),
                    pointDeltaAxis2: event.getDoubleValueField(.scrollWheelEventPointDeltaAxis2),
                    fixedPtDeltaAxis1: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1),
                    fixedPtDeltaAxis2: event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2),
                    hasZoomModifier: flags.contains(.maskCommand) || flags.contains(.maskControl),
                    frontmostBundleID: nil
                )

                let decision = MainActor.assumeIsolated {
                    controller.decideAction(for: snapshot)
                }

                switch decision {
                case .passThrough:
                    return Unmanaged.passUnretained(event)
                case .consume:
                    return nil
                case let .reverseInPlace(flipVertical, flipHorizontal, original):
                    if flipVertical {
                        event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -original.deltaAxis1)
                        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: -original.pointDeltaAxis1)
                        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -original.fixedPtDeltaAxis1)
                    }
                    if flipHorizontal {
                        event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: -original.deltaAxis2)
                        event.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: -original.pointDeltaAxis2)
                        event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: -original.fixedPtDeltaAxis2)
                    }
                    return Unmanaged.passUnretained(event)
                }
            },
            userInfo: selfPointer
        ) else {
            isTapActive = false
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        isTapActive = true
    }

    private func tearDownTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
        }
        eventTap = nil
        runLoopSource = nil
        isTapActive = false
    }

    private func handleTapDisabled() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
            isTapActive = true
            onStatusChange?(isTrusted, isTapActive)
        }
    }

    private func decideAction(for partialSnapshot: ScrollEventSnapshot) -> TapDecision {
        var snapshot = partialSnapshot
        snapshot.frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        let settings = settingsProvider()
        switch ScrollClassifier.classify(event: snapshot, settings: settings) {
        case .passThrough:
            return .passThrough

        case let .reverseInPlace(flipVertical, flipHorizontal):
            return .reverseInPlace(
                flipVertical: flipVertical,
                flipHorizontal: flipHorizontal,
                snapshot: snapshot
            )

        case let .smoothConsume(deltaX, deltaY):
            engine.enqueue(
                deltaX: deltaX,
                deltaY: deltaY,
                timestamp: CACurrentMediaTime(),
                settings: settings
            )
            startSmoothTimerIfNeeded()
            return .consume
        }
    }

    private func startSmoothTimerIfNeeded() {
        guard smoothTimer == nil else { return }
        lastFrameTimestamp = CACurrentMediaTime()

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

        let settings = settingsProvider()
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
        synthetic.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: Double(wheel1))
        synthetic.setDoubleValueField(.scrollWheelEventPointDeltaAxis2, value: Double(wheel2))
        synthetic.setIntegerValueField(.eventSourceUserData, value: ScrollClassifier.syntheticEventTag)

        if let cursorLocation = CGEvent(source: nil)?.location {
            synthetic.location = cursorLocation
        }
        synthetic.post(tap: .cgSessionEventTap)
    }
}
