import Foundation

enum SwitcherCommand: Equatable, Sendable {
    case none
    case show(items: [SwitcherWindowItem], selectedIndex: Int)
    case updateSelection(selectedIndex: Int)
    case updateItems(items: [SwitcherWindowItem], selectedIndex: Int)
    case commit(item: SwitcherWindowItem)
    case cancel
}

/// Deterministic MRU window order & selection state machine.
struct WindowSwitcherStateMachine: Sendable {
    private(set) var isActive: Bool = false
    private(set) var mode: SwitcherMode = .allWindows
    private(set) var items: [SwitcherWindowItem] = []
    private(set) var selectedIndex: Int = 0

    /// Tracks recent app activation order (higher sequence = more recent).
    private var appMRU: [Int32: UInt64] = [:]
    /// Tracks recent explicit window selection order by CGWindowID (higher sequence = more recent).
    private var windowMRU: [UInt32: UInt64] = [:]
    private var sequence: UInt64 = 0
    private var suppressConfirmation = false

    init() {}

    var selectedItem: SwitcherWindowItem? {
        guard isActive, selectedIndex >= 0, selectedIndex < items.count else {
            return nil
        }
        return items[selectedIndex]
    }

    mutating func recordAppActivation(pid: Int32) {
        sequence &+= 1
        appMRU[pid] = sequence
    }

    mutating func recordWindowFocus(pid: Int32, cgWindowID: UInt32?) {
        sequence &+= 1
        appMRU[pid] = sequence
        if let cgWindowID {
            windowMRU[cgWindowID] = sequence
        }
    }

    mutating func recordWindowActivation(item: SwitcherWindowItem) {
        recordWindowFocus(pid: item.pid, cgWindowID: item.id.cgWindowID)
    }

    /// Sorts candidate windows so the active frontmost window sits at index 0,
    /// followed by recently focused windows (including across Spaces / fullscreen) and current-space z-order,
    /// with minimized/hidden windows below ordered by MRU.
    func sortAndFilter(
        candidates: [SwitcherWindowItem],
        mode: SwitcherMode,
        includeMinimized: Bool
    ) -> [SwitcherWindowItem] {
        let filtered = candidates.filter { item in
            if !includeMinimized && (item.isMinimized || item.isHidden) {
                return false
            }
            switch mode {
            case .allWindows:
                return true
            case let .sameApp(pid):
                return item.pid == pid
            }
        }

        func recency(_ item: SwitcherWindowItem) -> UInt64 {
            item.id.cgWindowID.flatMap { windowMRU[$0] } ?? 0
        }

        func recentFirst(_ lhs: SwitcherWindowItem, _ rhs: SwitcherWindowItem) -> Bool {
            if recency(lhs) != recency(rhs) { return recency(lhs) > recency(rhs) }
            let left = appMRU[lhs.pid] ?? 0
            let right = appMRU[rhs.pid] ?? 0
            if left != right { return left > right }
            if lhs.zOrder != rhs.zOrder { return lhs.zOrder < rhs.zOrder }
            let nameOrder = lhs.appName.localizedCaseInsensitiveCompare(rhs.appName)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            if lhs.pid != rhs.pid { return lhs.pid < rhs.pid }
            if lhs.id.axIndex != rhs.id.axIndex { return lhs.id.axIndex < rhs.id.axIndex }
            return (lhs.id.cgWindowID ?? 0) < (rhs.id.cgWindowID ?? 0)
        }

        let active = filtered.filter { !$0.isMinimized && !$0.isHidden }
        let local = active.filter(\.isOnCurrentSpace).sorted {
            $0.zOrder == $1.zOrder ? recentFirst($0, $1) : $0.zOrder < $1.zOrder
        }
        let remote = active.filter { !$0.isOnCurrentSpace }.sorted(by: recentFirst)
        let inactive = filtered.filter { $0.isMinimized || $0.isHidden }.sorted(by: recentFirst)

        // Merge two independently ordered lists. Comparing some pairs by z-order and
        // others by MRU in a single sort can create a cycle (A < B < C < A).
        var ordered: [SwitcherWindowItem] = []
        var nextRemote = 0
        for window in local {
            if !ordered.isEmpty {
                while nextRemote < remote.count && recency(remote[nextRemote]) > recency(window) {
                    ordered.append(remote[nextRemote])
                    nextRemote += 1
                }
            }
            ordered.append(window)
        }
        ordered.append(contentsOf: remote.dropFirst(nextRemote))
        ordered.append(contentsOf: inactive)
        return ordered
    }

    mutating func trigger(
        mode: SwitcherMode,
        candidates: [SwitcherWindowItem],
        reverse: Bool,
        includeMinimized: Bool,
        frontWindowID: UInt32? = nil
    ) -> SwitcherCommand {
        if isActive {
            return step(delta: reverse ? -1 : 1)
        }

        let ordered = sortAndFilter(
            candidates: candidates,
            mode: mode,
            includeMinimized: includeMinimized
        )
        guard !ordered.isEmpty else {
            return .none
        }

        self.isActive = true
        self.mode = mode
        self.items = ordered
        if let frontWindowID {
            // The front window can be filtered out (e.g. a transient dialog).
            // Never skip the first candidate when it is already the previous window.
            let front = ordered.firstIndex { $0.id.cgWindowID == frontWindowID }
            let start = front ?? (reverse ? 0 : -1)
            selectedIndex = (start + (reverse ? -1 : 1) + ordered.count) % ordered.count
        } else if ordered.count >= 2 {
            self.selectedIndex = reverse ? ordered.count - 1 : 1
        } else {
            self.selectedIndex = 0
        }
        return .show(items: ordered, selectedIndex: selectedIndex)
    }

    mutating func refresh(
        candidates: [SwitcherWindowItem],
        includeMinimized: Bool
    ) -> SwitcherCommand {
        guard isActive else { return .none }
        let previouslySelected = selectedItem
        let ordered = sortAndFilter(
            candidates: candidates,
            mode: mode,
            includeMinimized: includeMinimized
        )
        guard !ordered.isEmpty else {
            resetSession()
            return .cancel
        }

        let nextSelectedIndex: Int
        if let prev = previouslySelected,
           let matchedIndex = ordered.firstIndex(where: { $0.matchesIdentity(of: prev) })
        {
            nextSelectedIndex = matchedIndex
        } else {
            nextSelectedIndex = min(selectedIndex, ordered.count - 1)
        }

        // Short-circuit when the refreshed list and selection are identical so the HUD avoids
        // tearing down cards or restarting in-flight thumbnail captures.
        if ordered == items && nextSelectedIndex == selectedIndex {
            return .none
        }

        items = ordered
        selectedIndex = nextSelectedIndex
        return .updateItems(items: items, selectedIndex: selectedIndex)
    }

    mutating func step(delta: Int) -> SwitcherCommand {
        guard isActive, !items.isEmpty else { return .none }
        let count = items.count
        suppressConfirmation = false
        selectedIndex = ((selectedIndex + delta) % count + count) % count
        return .updateSelection(selectedIndex: selectedIndex)
    }

    mutating func stepRow(delta: Int, columns: Int) -> SwitcherCommand {
        guard isActive, !items.isEmpty else { return .none }
        let count = items.count
        let safeColumns = max(1, columns)
        if count <= safeColumns || safeColumns == 1 {
            return step(delta: delta)
        }

        suppressConfirmation = false
        let col = selectedIndex % safeColumns
        let totalRows = (count + safeColumns - 1) / safeColumns
        let currentRow = selectedIndex / safeColumns
        let nextRow = ((currentRow + delta) % totalRows + totalRows) % totalRows
        let candidate = nextRow * safeColumns + col
        selectedIndex = min(candidate, count - 1)
        return .updateSelection(selectedIndex: selectedIndex)
    }

    mutating func select(index: Int) -> SwitcherCommand {
        guard isActive, index >= 0, index < items.count else { return .none }
        suppressConfirmation = false
        if selectedIndex == index {
            return .none
        }
        selectedIndex = index
        return .updateSelection(selectedIndex: selectedIndex)
    }

    mutating func confirm() -> SwitcherCommand {
        guard isActive, !suppressConfirmation, let item = selectedItem else {
            resetSession()
            return .cancel
        }
        recordWindowActivation(item: item)
        resetSession()
        return .commit(item: item)
    }

    mutating func selectAndConfirm(index: Int) -> SwitcherCommand {
        guard isActive, index >= 0, index < items.count else { return .none }
        suppressConfirmation = false
        selectedIndex = index
        return confirm()
    }

    mutating func cancel() -> SwitcherCommand {
        guard isActive else { return .none }
        resetSession()
        return .cancel
    }

    mutating func removeWindow(_ target: SwitcherWindowItem) -> SwitcherCommand {
        guard isActive else { return .none }
        items.removeAll { $0.matchesIdentity(of: target) }
        guard !items.isEmpty else {
            resetSession()
            return .cancel
        }
        selectedIndex = min(selectedIndex, items.count - 1)
        return .updateItems(items: items, selectedIndex: selectedIndex)
    }

    mutating func removeApp(pid: Int32) -> SwitcherCommand {
        guard isActive else { return .none }
        items.removeAll { $0.pid == pid }
        guard !items.isEmpty else {
            resetSession()
            return .cancel
        }
        selectedIndex = min(selectedIndex, items.count - 1)
        return .updateItems(items: items, selectedIndex: selectedIndex)
    }

    mutating func setWindowMinimized(
        _ target: SwitcherWindowItem,
        isMinimized: Bool,
        includeMinimized: Bool
    ) -> SwitcherCommand {
        guard isActive else { return .none }
        if !includeMinimized && isMinimized {
            return removeWindow(target)
        }
        guard let idx = items.firstIndex(where: { $0.matchesIdentity(of: target) }) else {
            return .none
        }
        if idx == selectedIndex {
            // Releasing the hold modifier must not immediately restore this window.
            suppressConfirmation = isMinimized
        }
        let existing = items[idx]
        items[idx] = SwitcherWindowItem(
            id: existing.id,
            pid: existing.pid,
            bundleID: existing.bundleID,
            appName: existing.appName,
            title: existing.title,
            isMinimized: isMinimized,
            isHidden: existing.isHidden,
            isFullscreen: existing.isFullscreen,
            isOnCurrentSpace: !isMinimized && existing.isOnCurrentSpace,
            zOrder: existing.zOrder
        )
        return .updateItems(items: items, selectedIndex: selectedIndex)
    }

    mutating func setAppHidden(
        pid: Int32,
        isHidden: Bool,
        includeMinimized: Bool
    ) -> SwitcherCommand {
        guard isActive else { return .none }
        if !includeMinimized && isHidden {
            return removeApp(pid: pid)
        }
        if selectedItem?.pid == pid { suppressConfirmation = isHidden }
        var changed = false
        for idx in items.indices where items[idx].pid == pid {
            let existing = items[idx]
            items[idx] = SwitcherWindowItem(
                id: existing.id,
                pid: existing.pid,
                bundleID: existing.bundleID,
                appName: existing.appName,
                title: existing.title,
                isMinimized: existing.isMinimized,
                isHidden: isHidden,
                isFullscreen: existing.isFullscreen,
                isOnCurrentSpace: existing.isOnCurrentSpace,
                zOrder: existing.zOrder
            )
            changed = true
        }
        guard changed else { return .none }
        return .updateItems(items: items, selectedIndex: selectedIndex)
    }

    private mutating func resetSession() {
        isActive = false
        suppressConfirmation = false
        items = []
        selectedIndex = 0
    }
}
