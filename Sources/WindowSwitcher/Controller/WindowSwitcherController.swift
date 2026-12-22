import AppKit
import Foundation
import DeskLiltCore
import DeskLiltSystem
import OSLog

private let switcherLogger = Logger(subsystem: DeskLiltIdentity.bundleID, category: "WindowSwitcher")

@MainActor
package final class WindowSwitcherController {
    /// Short show delay matching AltTab's anti-flicker behavior: quick Cmd+Tab press-and-release switches
    /// silently without flashing the HUD, while holding Cmd or tapping Tab again reveals the panel immediately.
    private static let showDelaySeconds: TimeInterval = 0.09

    private var stateMachine = WindowSwitcherStateMachine()
    private var warmCache: [DiscoveredWindow] = []
    private var discoveredByID: [SwitcherWindowID: DiscoveredWindow] = [:]
    private var iconCache: [Int32: NSImage] = [:]
    private let panel = WindowSwitcherPanel()
    private let thumbnails = WindowThumbnailService()

    private var outsideClickMonitor: Any?
    private var cacheRefreshWorkItem: DispatchWorkItem?
    private var pendingShowWorkItem: DispatchWorkItem?
    private var sessionGeneration: UInt64 = 0
    private var pendingScan: PendingWindowScan?
    private var cacheRevision: UInt64 = 0
    private var isWarmRefreshInFlight: Bool = false
    private var isEnabled: Bool = true
    private var includeMinimizedInCache: Bool = false

    package var onSessionActiveChanged: ((Bool) -> Void)?

    package var isActive: Bool {
        stateMachine.isActive || pendingScan != nil
    }

    package init() {
        recordCurrentFrontmostFocus()

        panel.onHoverSelect = { [weak self] index in
            guard let self else { return }
            let command = self.stateMachine.select(index: index)
            self.apply(command: command)
        }

        panel.onClickCommit = { [weak self] index in
            guard let self else { return }
            _ = self.stateMachine.select(index: index)
            self.commitIfActive()
        }

        panel.onClickCloseRow = { [weak self] index in
            guard let self else { return }
            self.closeWindow(at: index)
        }

        panel.onRequestScreenPermission = { [weak self] in
            self?.cancelIfActive()
            WindowThumbnailService.requestPermissionAndOpenSettings()
        }
    }

    package func start(enabled: Bool, includeMinimized: Bool) {
        self.isEnabled = enabled
        self.includeMinimizedInCache = includeMinimized
        guard enabled else { return }
        refreshWarmCacheNow()
    }

    package func updateConfiguration(enabled: Bool, includeMinimized: Bool) {
        let enabledChanged = self.isEnabled != enabled
        let minimizedChanged = self.includeMinimizedInCache != includeMinimized
        self.isEnabled = enabled
        self.includeMinimizedInCache = includeMinimized

        guard enabledChanged || minimizedChanged else { return }
        cacheRevision &+= 1
        guard enabled else {
            stop()
            return
        }
        if isActive { cancelIfActive() }
        warmCache.removeAll()

        if enabledChanged {
            refreshWarmCacheNow()
        } else {
            scheduleWarmCacheRefresh(delay: 0.05)
        }
    }

    package func onPermissionGranted() {
        guard isEnabled else { return }
        refreshWarmCacheNow()
    }

    package func stop() {
        isEnabled = false
        cacheRefreshWorkItem?.cancel()
        cacheRefreshWorkItem = nil
        cancelIfActive()
        warmCache.removeAll()
        thumbnails.clearCache()
    }

    package func recordAppActivation(pid: Int32) {
        guard isEnabled, pid != ProcessInfo.processInfo.processIdentifier else { return }
        let frontWID = WindowDiscovery.frontmostOnScreenWindowID(for: pid)
        stateMachine.recordWindowFocus(pid: pid, cgWindowID: frontWID)
        scheduleWarmCacheRefresh(delay: 0.15)
    }

    package func workspaceApplicationsChanged() {
        scheduleWarmCacheRefresh(delay: 0.10)
    }

    package func workspaceSpaceChanged() {
        recordCurrentFrontmostFocus()
        scheduleWarmCacheRefresh(delay: 0.08)
    }

    package func handleKeyDecision(_ decision: SwitcherKeyDecision, settings: WindowSwitcherSettings) {
        guard isEnabled else { return }
        if pendingScan != nil {
            switch decision {
            case .cancel, .cancelAndPassThrough:
                cancelIfActive()
                return
            case .triggerAll, .triggerSameApp:
                // A new shortcut replaces a previous scan that has not resolved yet.
                pendingScan = nil
            default:
                pendingScan?.record(decision)
                return
            }
        }
        switch decision {
        case .passThrough, .consume, .cancelAndPassThrough:
            break

        case let .triggerAll(reverse):
            trigger(mode: .allWindows, reverse: reverse, settings: settings)

        case let .triggerSameApp(reverse):
            guard let frontApp = ApplicationCatalog.frontmostApplication,
                  frontApp.processIdentifier != ProcessInfo.processInfo.processIdentifier
            else {
                notifyActiveStateIfNeeded(false)
                return
            }
            trigger(mode: .sameApp(pid: frontApp.processIdentifier), reverse: reverse, settings: settings)

        case let .step(delta):
            revealPendingPanelImmediatelyIfNeeded()
            let command = stateMachine.step(delta: delta)
            apply(command: command)

        case let .stepRow(delta):
            revealPendingPanelImmediatelyIfNeeded()
            let command = stateMachine.stepRow(delta: delta, columns: panel.currentColumnCount)
            apply(command: command)

        case let .selectAndCommit(index):
            let command = stateMachine.selectAndConfirm(index: index)
            apply(command: command)

        case .commit:
            commitIfActive()

        case .cancel:
            cancelIfActive()

        case .closeSelected:
            revealPendingPanelImmediatelyIfNeeded()
            guard let selected = stateMachine.selectedItem else { return }
            closeWindow(item: selected)

        case .minimizeSelected:
            revealPendingPanelImmediatelyIfNeeded()
            guard let selected = stateMachine.selectedItem,
                  let target = discoveredByID[selected.id]
            else {
                return
            }
            if let nextMinimized = WindowActions.toggleMinimize(target) {
                cacheRevision &+= 1
                let updatedItem = SwitcherWindowItem(
                    id: target.item.id,
                    pid: target.item.pid,
                    bundleID: target.item.bundleID,
                    appName: target.item.appName,
                    title: target.item.title,
                    isMinimized: nextMinimized,
                    isHidden: target.item.isHidden,
                    isFullscreen: target.item.isFullscreen,
                    isOnCurrentSpace: nextMinimized ? false : target.item.isOnCurrentSpace,
                    zOrder: target.item.zOrder
                )
                let updated = DiscoveredWindow(item: updatedItem, axHandle: target.axHandle)
                discoveredByID[selected.id] = updated
                if let index = warmCache.firstIndex(where: { $0.item.matchesIdentity(of: selected) }) {
                    warmCache[index] = updated
                }
                let command = stateMachine.setWindowMinimized(
                    selected,
                    isMinimized: nextMinimized,
                    includeMinimized: settings.showMinimized
                )
                apply(command: command)
                scheduleWarmCacheRefresh(delay: 0.12)
            }

        case .hideSelected:
            revealPendingPanelImmediatelyIfNeeded()
            guard let selected = stateMachine.selectedItem else { return }
            if WindowActions.hideApp(pid: selected.pid) {
                cacheRevision &+= 1
                let command = stateMachine.setAppHidden(
                    pid: selected.pid,
                    isHidden: true,
                    includeMinimized: settings.showMinimized
                )
                apply(command: command)
                scheduleWarmCacheRefresh(delay: 0.12)
            }

        case .quitSelected:
            revealPendingPanelImmediatelyIfNeeded()
            guard let selected = stateMachine.selectedItem else { return }
            if WindowActions.quitApp(pid: selected.pid) {
                cacheRevision &+= 1
                warmCache.removeAll { $0.item.pid == selected.pid }
                discoveredByID = discoveredByID.filter { $0.value.item.pid != selected.pid }
                let command = stateMachine.removeApp(pid: selected.pid)
                apply(command: command)
                scheduleWarmCacheRefresh(delay: 0.20)
            }
        }
    }

    package func commitIfActive() {
        cancelPendingShow()
        guard stateMachine.isActive else {
            notifyActiveStateIfNeeded(false)
            return
        }
        let command = stateMachine.confirm()
        apply(command: command)
    }

    package func cancelIfActive() {
        pendingScan = nil
        sessionGeneration &+= 1
        cancelPendingShow()
        let command = stateMachine.cancel()
        if command == .none {
            cleanupSessionUI()
            notifyActiveStateIfNeeded(false)
            return
        }
        apply(command: command)
    }

    // MARK: - Trigger & Background Live Reconciliation

    private func trigger(mode: SwitcherMode, reverse: Bool, settings: WindowSwitcherSettings) {
        if stateMachine.isActive {
            revealPendingPanelImmediatelyIfNeeded()
            let command = stateMachine.step(delta: reverse ? -1 : 1)
            apply(command: command)
            return
        }

        let frontID = recordCurrentFrontmostFocus()
        let includeMinimized = settings.showMinimized
        let cached = WindowDiscovery.reconcileCached(
            warmCache, mode: mode, includeMinimized: includeMinimized
        )
        sessionGeneration &+= 1
        let generation = sessionGeneration
        let revision = cacheRevision
        let needsScan = PendingWindowScan.needsFreshSnapshot(cached, frontID: frontID)
        if needsScan {
            pendingScan = PendingWindowScan()
            // A slow or hung app must not cause a delayed switch after the user has moved on.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.sessionGeneration == generation, self.pendingScan != nil else { return }
                self.cancelIfActive()
            }
        } else {
            beginSession(with: cached, frontID: frontID, mode: mode, reverse: reverse, includeMinimized: includeMinimized)
        }

        WindowDiscovery.discoverAsync(
            mode: mode, includeMinimized: includeMinimized, priority: .userInitiated
        ) { [weak self] result in
            guard let self, !result.wasCancelled, self.isEnabled, self.sessionGeneration == generation,
                  self.cacheRevision == revision else { return }
            let fresh = result.windows
            if case .allWindows = mode { self.warmCache = fresh }
            if let pending = self.pendingScan {
                self.pendingScan = nil
                guard frontID == self.recordCurrentFrontmostFocus() else {
                    self.cancelIfActive()
                    return
                }
                self.beginSession(with: fresh, frontID: frontID, mode: mode, reverse: reverse, includeMinimized: includeMinimized)
                for decision in pending.decisions where self.stateMachine.isActive {
                    self.handleKeyDecision(decision, settings: settings)
                }
                return
            }
            guard self.stateMachine.isActive else { return }
            self.indexWindows(fresh)
            let command = self.stateMachine.refresh(
                candidates: fresh.map(\.item), includeMinimized: includeMinimized
            )
            self.apply(command: command)
        }
    }

    private func indexWindows(_ windows: [DiscoveredWindow]) {
        discoveredByID = Dictionary(windows.map { ($0.item.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private func beginSession(
        with windows: [DiscoveredWindow], frontID: UInt32?, mode: SwitcherMode, reverse: Bool, includeMinimized: Bool
    ) {
        indexWindows(windows)
        iconCache.removeAll(keepingCapacity: true)
        let command = stateMachine.trigger(
            mode: mode, candidates: windows.map(\.item), reverse: reverse,
            includeMinimized: includeMinimized, frontWindowID: frontID
        )
        guard command != .none else {
            discoveredByID.removeAll()
            notifyActiveStateIfNeeded(false)
            return
        }
        switcherLogger.info("Triggered switcher with \(windows.count) candidates")
        apply(command: command, allowShowDelay: true)
    }

    private func closeWindow(at index: Int) {
        guard stateMachine.isActive, index >= 0, index < stateMachine.items.count else { return }
        let targetItem = stateMachine.items[index]
        closeWindow(item: targetItem)
    }

    private func closeWindow(item: SwitcherWindowItem) {
        guard let target = discoveredByID[item.id] else { return }
        if WindowActions.close(target) {
            cacheRevision &+= 1
            discoveredByID.removeValue(forKey: item.id)
            warmCache.removeAll { $0.item.matchesIdentity(of: item) }
            let command = stateMachine.removeWindow(item)
            apply(command: command)
            scheduleWarmCacheRefresh(delay: 0.15)
        }
    }

    // MARK: - Command Rendering & Anti-Flicker Show Delay

    private func apply(command: SwitcherCommand, allowShowDelay: Bool = false) {
        switch command {
        case .none:
            break

        case let .show(items, selectedIndex):
            notifyActiveStateIfNeeded(true)
            if allowShowDelay {
                scheduleDelayedPanelShow()
            } else {
                presentPanel(items: items, selectedIndex: selectedIndex)
            }

        case let .updateSelection(selectedIndex):
            if panel.isVisible {
                panel.updateSelection(selectedIndex: selectedIndex)
            }

        case let .updateItems(items, selectedIndex):
            if panel.isVisible {
                let rows = makeRowViewModels(from: items)
                panel.updateItems(
                    rows: rows,
                    selectedIndex: selectedIndex,
                    modeTitle: modeTitle(for: items),
                    hasScreenPermission: WindowThumbnailService.hasPermission
                )
                refreshThumbnailsForActiveSession(onlyMissingOrChanged: true)
            }

        case let .commit(item):
            cancelPendingShow()
            let target = discoveredByID[item.id]
            cleanupSessionUI()
            notifyActiveStateIfNeeded(false)
            if let target {
                WindowActions.activate(target)
            } else {
                WindowActions.activate(DiscoveredWindow(item: item, axHandle: nil))
            }
            scheduleWarmCacheRefresh(delay: 0.12)

        case .cancel:
            cancelPendingShow()
            cleanupSessionUI()
            notifyActiveStateIfNeeded(false)
        }
    }

    private func scheduleDelayedPanelShow() {
        cancelPendingShow()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.stateMachine.isActive else { return }
            self.pendingShowWorkItem = nil
            self.presentPanel(items: self.stateMachine.items, selectedIndex: self.stateMachine.selectedIndex)
        }
        pendingShowWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.showDelaySeconds, execute: work)
    }

    private func revealPendingPanelImmediatelyIfNeeded() {
        guard pendingShowWorkItem != nil, stateMachine.isActive, !panel.isVisible else { return }
        cancelPendingShow()
        presentPanel(items: stateMachine.items, selectedIndex: stateMachine.selectedIndex)
    }

    private func cancelPendingShow() {
        pendingShowWorkItem?.cancel()
        pendingShowWorkItem = nil
    }

    private func presentPanel(items: [SwitcherWindowItem], selectedIndex: Int) {
        let rows = makeRowViewModels(from: items)
        panel.show(
            rows: rows,
            selectedIndex: selectedIndex,
            modeTitle: modeTitle(for: items),
            hasScreenPermission: WindowThumbnailService.hasPermission
        )
        installOutsideClickMonitor()
        refreshThumbnailsForActiveSession()
    }

    private func refreshThumbnailsForActiveSession(onlyMissingOrChanged: Bool = false) {
        let activeGeneration = sessionGeneration
        let windowIDs = panel.prioritizedWindowIDs
        thumbnails.captureThumbnails(
            for: windowIDs,
            onlyMissingOrChanged: onlyMissingOrChanged
        ) { [weak self] wid, image in
            guard let self,
                  self.stateMachine.isActive,
                  self.sessionGeneration == activeGeneration,
                  self.panel.isVisible
            else {
                return
            }
            self.panel.updateThumbnail(for: wid, image: image)
        }
    }

    // MARK: - Warm Cache

    private func scheduleWarmCacheRefresh(delay: TimeInterval) {
        guard isEnabled else { return }
        cacheRefreshWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refreshWarmCacheNow()
        }
        cacheRefreshWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func refreshWarmCacheNow() {
        guard isEnabled, !isWarmRefreshInFlight else { return }
        isWarmRefreshInFlight = true
        let revision = cacheRevision
        let includeMinimized = includeMinimizedInCache
        WindowDiscovery.discoverAsync(
            mode: .allWindows, includeMinimized: includeMinimized, priority: .background
        ) { [weak self] result in
            guard let self else { return }
            self.isWarmRefreshInFlight = false
            if result.wasCancelled {
                self.scheduleWarmCacheRefresh(delay: 0.05)
                return
            }
            let fresh = result.windows
            guard self.isEnabled else { return }
            guard self.cacheRevision == revision else {
                self.scheduleWarmCacheRefresh(delay: 0.05)
                return
            }
            self.warmCache = fresh
            let activeWindowIDs = fresh
                .filter { $0.item.isOnCurrentSpace && !$0.item.isMinimized && !$0.item.isHidden }
                .sorted { $0.item.zOrder < $1.item.zOrder }
                .compactMap(\.item.id.cgWindowID)
            let validIDs = Set(fresh.compactMap(\.item.id.cgWindowID))
            self.thumbnails.pruneCache(keeping: validIDs)
            if !self.isActive {
                self.thumbnails.warmCapture(windowIDs: activeWindowIDs)
            }
        }
    }

    @discardableResult
    private func recordCurrentFrontmostFocus() -> UInt32? {
        guard let frontApp = ApplicationCatalog.frontmostApplication,
              frontApp.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else {
            return nil
        }
        let pid = frontApp.processIdentifier
        let frontWID = WindowDiscovery.frontmostOnScreenWindowID(for: pid)
        stateMachine.recordWindowFocus(pid: pid, cgWindowID: frontWID)
        return frontWID
    }

    // MARK: - Helpers

    private func makeRowViewModels(from items: [SwitcherWindowItem]) -> [SwitcherRowViewModel] {
        items.map { item in
            SwitcherRowViewModel(
                item: item,
                icon: resolvedIcon(for: item.pid),
                thumbnail: thumbnails.cachedThumbnail(for: item.id.cgWindowID)
            )
        }
    }

    private func resolvedIcon(for pid: Int32) -> NSImage? {
        if let cached = iconCache[pid] {
            return cached
        }
        if let icon = ApplicationCatalog.icon(for: pid) {
            iconCache[pid] = icon
            return icon
        }
        return ApplicationCatalog.defaultApplicationIcon
    }

    private func modeTitle(for items: [SwitcherWindowItem]) -> String {
        switch stateMachine.mode {
        case .allWindows:
            return "窗口切换"
        case let .sameApp(pid):
            let appName = items.first?.appName
                ?? ApplicationCatalog.localizedName(for: pid)
                ?? "当前应用"
            return "应用内窗口 · \(appName)"
        }
    }

    private func cleanupSessionUI() {
        thumbnails.cancelActiveBatch()
        removeOutsideClickMonitor()
        panel.hide()
        discoveredByID.removeAll()
        iconCache.removeAll()
    }

    private func installOutsideClickMonitor() {
        guard outsideClickMonitor == nil else { return }
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible else { return }
                let clickLocation = NSEvent.mouseLocation
                if !self.panel.windowFrame.contains(clickLocation) {
                    self.cancelIfActive()
                }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    private func notifyActiveStateIfNeeded(_ active: Bool) {
        onSessionActiveChanged?(active)
    }
}
