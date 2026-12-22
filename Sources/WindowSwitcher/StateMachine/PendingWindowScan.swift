/// A cached list without the foreground window cannot safely select index 1.
/// Keep navigation and a quick release in order, never defer destructive keys.
struct PendingWindowScan {
    private(set) var decisions: [SwitcherKeyDecision] = []

    static func needsFreshSnapshot(_ windows: [DiscoveredWindow], frontID: UInt32?) -> Bool {
        guard let frontID else { return windows.isEmpty }
        return !windows.contains { $0.item.id.cgWindowID == frontID && $0.item.isOnCurrentSpace }
    }

    mutating func record(_ decision: SwitcherKeyDecision) {
        guard decisions.last != .commit else { return }
        switch decision {
        case .step, .stepRow, .selectAndCommit, .commit:
            decisions.append(decision)
        default:
            break
        }
    }
}
