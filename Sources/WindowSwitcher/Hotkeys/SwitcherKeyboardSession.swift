import DeskLiltCore

/// Update the input state synchronously. UI work queued before a reset must never
/// reopen the HUD or run a pending action after permissions or tap state change.
package struct SwitcherKeyboardSession {
    package init() {}

    private(set) package var isEngaged = false
    private(set) package var generation: UInt64 = 0
    private(set) package var sessionID: UInt64 = 0

    package mutating func finish(ifCurrent id: UInt64) {
        if sessionID == id { isEngaged = false }
    }

    package mutating func invalidate() {
        generation &+= 1
        isEngaged = false
    }

    package mutating func keyDown(
        keyCode: UInt16, flags: SwitcherModifierFlags, settings: WindowSwitcherSettings, isAutoRepeat: Bool = false
    ) -> SwitcherKeyDecision {
        if isEngaged && !flags.contains(WindowSwitcherHotkey.holdModifier(for: settings.shortcut)) {
            invalidate()
            return .cancelAndPassThrough
        }
        let decision = WindowSwitcherHotkey.decideKeyDown(
            keyCode: keyCode, flags: flags, isActive: isEngaged, settings: settings, isAutoRepeat: isAutoRepeat
        )
        switch decision {
        case .triggerAll, .triggerSameApp:
            sessionID &+= 1
            isEngaged = true
        case .commit, .cancel:
            isEngaged = false
        default:
            break
        }
        return decision
    }

    package mutating func release(flags: SwitcherModifierFlags, shortcut: WindowSwitcherShortcut) -> Bool {
        guard WindowSwitcherHotkey.shouldCommitOnFlagsChanged(
            flags: flags, isActive: isEngaged, shortcut: shortcut
        ) else { return false }
        isEngaged = false
        return true
    }
}
