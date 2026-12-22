import ApplicationServices
import CoreGraphics

extension WindowDiscovery {
    private static let excludedSubroles: Set<String> = [
        "AXSystemDialog",
        "AXFloatingWindow",
        "AXSheet",
        "AXPopover",
        "AXDrawer",
        "AXHelpTag",
        "AXUnknown",
    ]

    static func refreshedItem(
        _ item: SwitcherWindowItem,
        quartz: QuartzSnapshot,
        isHidden: Bool,
        includeMinimized: Bool
    ) -> SwitcherWindowItem? {
        let visible = item.id.cgWindowID.flatMap { quartz.onScreenByID[$0] }
        let known = visible ?? item.id.cgWindowID.flatMap { quartz.allByID[$0] }
        if let known, known.pid != item.pid { return nil }
        let minimized = visible == nil && item.isMinimized
        if minimized || isHidden {
            guard includeMinimized else { return nil }
        } else if visible == nil {
            // Keep a fullscreen window on a different Space only while Quartz still lists it.
            guard item.isFullscreen, known != nil else { return nil }
        }
        return SwitcherWindowItem(
            id: item.id,
            pid: item.pid,
            bundleID: item.bundleID,
            appName: item.appName,
            title: item.title,
            isMinimized: minimized,
            isHidden: isHidden,
            isFullscreen: item.isFullscreen,
            isOnCurrentSpace: visible != nil,
            zOrder: known?.zOrder ?? Int.max
        )
    }

    static func matchWindows(
        app: AppScanInput,
        quartz: QuartzSnapshot,
        includeMinimized: Bool,
        windows: [AXWindowReader.BatchAXAttributes]
    ) -> [SwitcherWindowItem] {
        let pid = app.pid
        // Reserve exact identities before attempting any geometry match, independent of AX order.
        let reserved = Set(windows.compactMap(\.cgWindowID))
        let candidates = quartz.allByPID[pid] ?? quartz.onScreenByPID[pid] ?? []
        let inferredIDs: [UInt32?] = windows.map { attrs in
            guard attrs.cgWindowID == nil, !attrs.isMinimized, !app.isHidden, let bounds = attrs.bounds else {
                return nil
            }
            return bestBoundsMatch(axBounds: bounds, candidates: candidates, excluding: reserved)?.cgWindowID
        }
        // Multiple AX windows competing for one thumbnail are unsafe even if their bounds differ slightly.
        var counts: [UInt32: Int] = [:]
        for case let id? in inferredIDs {
            counts[id, default: 0] += 1
        }
        var emitted = Set<UInt32>()
        var results: [SwitcherWindowItem] = []
        results.reserveCapacity(windows.count)
        for (axIndex, attrs) in windows.enumerated() {
            if let role = attrs.role, role != kAXWindowRole {
                continue
            }
            if let subrole = attrs.subrole, excludedSubroles.contains(subrole) {
                continue
            }

            let isMinimized = attrs.isMinimized
            if !includeMinimized && (isMinimized || app.isHidden) {
                continue
            }

            if !isMinimized && !app.isHidden, let size = attrs.size {
                if size.width < 60 || size.height < 40 {
                    continue
                }
            }

            let finalCGID = attrs.cgWindowID ?? inferredIDs[axIndex].flatMap { counts[$0] == 1 ? $0 : nil }
            let visible = finalCGID.flatMap { quartz.onScreenByID[$0] }
            let known = visible ?? finalCGID.flatMap { quartz.allByID[$0] }
            if let known, known.pid != pid { continue }
            let isOnCurrentSpace = visible != nil
            if !isOnCurrentSpace && !isMinimized && !app.isHidden {
                guard attrs.isFullscreen, known != nil else { continue }
            }
            if let finalCGID, !emitted.insert(finalCGID).inserted { continue }
            let zOrder = known?.zOrder ?? Int.max
            let windowID = SwitcherWindowID(pid: pid, cgWindowID: finalCGID, axIndex: axIndex)

            let item = SwitcherWindowItem(
                id: windowID,
                pid: pid,
                bundleID: app.bundleID,
                appName: app.appName,
                title: attrs.title,
                isMinimized: isMinimized,
                isHidden: app.isHidden,
                isFullscreen: attrs.isFullscreen,
                isOnCurrentSpace: isOnCurrentSpace,
                zOrder: zOrder
            )
            results.append(item)
        }
        return results
    }

    private static func bestBoundsMatch(
        axBounds: CGRect,
        candidates: [QuartzWindowInfo],
        excluding matchedIDs: Set<UInt32>
    ) -> QuartzWindowInfo? {
        var best: QuartzWindowInfo?
        var bestScore = CGFloat.greatestFiniteMagnitude

        for candidate in candidates where !matchedIDs.contains(candidate.cgWindowID) {
            let score = abs(candidate.bounds.origin.x - axBounds.origin.x)
                + abs(candidate.bounds.origin.y - axBounds.origin.y)
                + abs(candidate.bounds.width - axBounds.width)
                + abs(candidate.bounds.height - axBounds.height)
            if score < bestScore {
                bestScore = score
                best = candidate
            } else if score == bestScore {
                // Equal candidates are ambiguous. Never guess which AX handle should receive W or M.
                best = nil
            }
        }

        return bestScore <= 44 ? best : nil
    }
}
