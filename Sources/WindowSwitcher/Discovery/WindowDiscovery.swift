import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import DeskLiltSystem

private final class LockedResultBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var slots: [[DiscoveredWindow]]

    init(count: Int) {
        self.slots = [[DiscoveredWindow]](repeating: [], count: count)
    }

    func set(_ windows: [DiscoveredWindow], at index: Int) {
        lock.lock()
        slots[index] = windows
        lock.unlock()
    }

    func flattened() -> [DiscoveredWindow] {
        lock.lock()
        defer { lock.unlock() }
        return slots.flatMap { $0 }
    }
}

enum WindowDiscoveryPriority {
    case userInitiated
    case background
}

struct WindowDiscoveryResult {
    let windows: [DiscoveredWindow]
    let wasCancelled: Bool
}

final class ScanCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }
}

enum WindowDiscovery {
    /// User-triggered discovery stays on a serial queue. A running background scan
    /// is signalled to stop before the user scan is queued behind it.
    private static let scanQueue = DispatchQueue(
        label: "DeskLilt.WindowDiscovery",
        qos: .userInteractive
    )
    @MainActor private static var activeBackgroundScan: ScanCancellation?
    @MainActor private static var backgroundRequestID: UInt64 = 0

    // MARK: - Fast Instant Snapshot + Background Full Scan

    /// Runs a concurrent batch AX scan off the main thread, using only Accessibility + Quartz metadata.
    @MainActor
    static func discoverAsync(
        mode: SwitcherMode,
        includeMinimized: Bool,
        priority: WindowDiscoveryPriority = .userInitiated,
        completion: @escaping @MainActor (WindowDiscoveryResult) -> Void
    ) {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let apps = collectAppInputs(mode: mode, excludingPID: selfPID)

        if priority == .background {
            activeBackgroundScan?.cancel()
            let cancellation = ScanCancellation()
            activeBackgroundScan = cancellation
            backgroundRequestID &+= 1
            let requestID = backgroundRequestID
            scanQueue.async {
                let discovered = performConcurrentDiscovery(
                    apps: apps,
                    includeMinimized: includeMinimized,
                    excludingPID: selfPID,
                    cancellation: cancellation
                )
                DispatchQueue.main.async {
                    if backgroundRequestID == requestID { activeBackgroundScan = nil }
                    completion(WindowDiscoveryResult(windows: discovered, wasCancelled: cancellation.isCancelled))
                }
            }
            return
        }

        activeBackgroundScan?.cancel()
        activeBackgroundScan = nil
        backgroundRequestID &+= 1
        scanQueue.async {
            let discovered = performConcurrentDiscovery(
                apps: apps,
                includeMinimized: includeMinimized,
                excludingPID: selfPID
            )
            DispatchQueue.main.async {
                completion(WindowDiscoveryResult(windows: discovered, wasCancelled: false))
            }
        }
    }

    /// Recheck Quartz visibility and ownership before reusing cached AX handles.
    @MainActor
    static func reconcileCached(
        _ cached: [DiscoveredWindow],
        mode: SwitcherMode,
        includeMinimized: Bool
    ) -> [DiscoveredWindow] {
        guard !cached.isEmpty else { return [] }
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let quartz = collectQuartzSnapshot(excludingPID: selfPID)

        var runningByPID: [Int32: ApplicationHandle] = [:]
        for app in ApplicationCatalog.runningApplications where !app.isTerminated {
            runningByPID[app.processIdentifier] = app
        }

        var updated: [DiscoveredWindow] = []
        updated.reserveCapacity(cached.count)

        for entry in cached {
            let pid = entry.item.pid
            if case let .sameApp(targetPID) = mode, pid != targetPID {
                continue
            }
            guard let app = runningByPID[pid] else {
                continue
            }

            if let item = refreshedItem(
                entry.item,
                quartz: quartz,
                isHidden: app.isHidden,
                includeMinimized: includeMinimized
            ) {
                updated.append(DiscoveredWindow(item: item, axHandle: entry.axHandle))
            }
        }

        return updated
    }

    // MARK: - Concurrent Background Scanning

    @MainActor
    private static func collectAppInputs(mode: SwitcherMode, excludingPID selfPID: pid_t) -> [AppScanInput] {
        switch mode {
        case let .sameApp(pid):
            guard pid != selfPID,
                  let app = ApplicationCatalog.application(pid: pid),
                  !app.isTerminated
            else {
                return []
            }
            return [AppScanInput(
                pid: pid,
                bundleID: app.bundleIdentifier,
                appName: app.localizedName ?? app.bundleIdentifier ?? "App",
                isHidden: app.isHidden
            )]
        case .allWindows:
            return ApplicationCatalog.runningApplications.compactMap { app in
                guard app.processIdentifier != selfPID,
                      !app.isTerminated,
                      app.activationPolicy == .regular
                else {
                    return nil
                }
                return AppScanInput(
                    pid: app.processIdentifier,
                    bundleID: app.bundleIdentifier,
                    appName: app.localizedName ?? app.bundleIdentifier ?? "App",
                    isHidden: app.isHidden
                )
            }
        }
    }

    private static func performConcurrentDiscovery(
        apps: [AppScanInput],
        includeMinimized: Bool,
        excludingPID selfPID: pid_t,
        cancellation: ScanCancellation? = nil
    ) -> [DiscoveredWindow] {
        guard !apps.isEmpty, cancellation?.isCancelled != true else { return [] }
        let quartz = collectQuartzSnapshot(excludingPID: selfPID)

        // A fullscreen app may own only off-Space windows. AX distinguishes them from hidden windows.
        let filteredApps = apps.filter { app in
            includeMinimized || (!app.isHidden && (quartz.onScreenByPID[app.pid] != nil || quartz.allByPID[app.pid] != nil))
        }
        guard !filteredApps.isEmpty else { return [] }

        let buffer = LockedResultBuffer(count: filteredApps.count)

        DispatchQueue.concurrentPerform(iterations: filteredApps.count) { index in
            guard cancellation?.isCancelled != true else { return }
            let app = filteredApps[index]
            let windows = scanSingleApp(
                app: app,
                quartz: quartz,
                includeMinimized: includeMinimized,
                cancellation: cancellation
            )
            buffer.set(windows, at: index)
        }

        return cancellation?.isCancelled == true ? [] : buffer.flattened()
    }

    private static func scanSingleApp(
        app: AppScanInput,
        quartz: QuartzSnapshot,
        includeMinimized: Bool,
        cancellation: ScanCancellation? = nil
    ) -> [DiscoveredWindow] {
        let appElement = AXUIElementCreateApplication(app.pid)
        AXUIElementSetMessagingTimeout(appElement, 0.06)
        let axWindows = AXWindowReader.copyAXWindows(from: appElement)
        var attributes: [AXWindowReader.BatchAXAttributes] = []
        for window in axWindows {
            guard cancellation?.isCancelled != true else { return [] }
            // AX timeouts are per element. Stop probing this process if it stops responding.
            AXUIElementSetMessagingTimeout(window, 0.06)
            guard var attrs = AXWindowReader.copyBatchAttributes(from: window) else { break }
            attrs.cgWindowID = DynamicBridges.resolveCGWindowID(for: window)
            attributes.append(attrs)
        }

        let items = matchWindows(app: app, quartz: quartz, includeMinimized: includeMinimized, windows: attributes)
        if items.isEmpty, let front = quartz.onScreenByPID[app.pid]?.first {
            // No reliable AX match. Permit app activation without exposing another window's close button.
            let item = SwitcherWindowItem(
                id: SwitcherWindowID(pid: app.pid, cgWindowID: front.cgWindowID),
                pid: app.pid,
                bundleID: app.bundleID,
                appName: app.appName,
                title: app.appName,
                isHidden: app.isHidden,
                zOrder: front.zOrder
            )
            return [DiscoveredWindow(item: item, axHandle: nil)]
        }
        return items.map { item in
            DiscoveredWindow(item: item, axHandle: AXWindowHandle(axWindows[item.id.axIndex]))
        }
    }
}
