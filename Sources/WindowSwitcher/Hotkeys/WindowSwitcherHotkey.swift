import DeskLiltCore

package struct SwitcherModifierFlags: OptionSet, Equatable, Sendable {
    package let rawValue: UInt8

    package init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    package static let command = SwitcherModifierFlags(rawValue: 1 << 0)
    package static let option = SwitcherModifierFlags(rawValue: 1 << 1)
    package static let control = SwitcherModifierFlags(rawValue: 1 << 2)
    package static let shift = SwitcherModifierFlags(rawValue: 1 << 3)
}

package enum SwitcherKeyCode {
    package static let tab: UInt16 = 48
    package static let grave: UInt16 = 50
    package static let escape: UInt16 = 53
    package static let returnKey: UInt16 = 36
    package static let keypadEnter: UInt16 = 76
    package static let leftArrow: UInt16 = 123
    package static let rightArrow: UInt16 = 124
    package static let downArrow: UInt16 = 125
    package static let upArrow: UInt16 = 126
    package static let keyW: UInt16 = 13
    package static let keyH: UInt16 = 4
    package static let keyQ: UInt16 = 12
    package static let keyM: UInt16 = 46

    package static let digit1: UInt16 = 18
    package static let digit2: UInt16 = 19
    package static let digit3: UInt16 = 20
    package static let digit4: UInt16 = 21
    package static let digit5: UInt16 = 23
    package static let digit6: UInt16 = 22
    package static let digit7: UInt16 = 26
    package static let digit8: UInt16 = 28
    package static let digit9: UInt16 = 25

    package static func digitIndex(for keyCode: UInt16) -> Int? {
        switch keyCode {
        case digit1: return 0
        case digit2: return 1
        case digit3: return 2
        case digit4: return 3
        case digit5: return 4
        case digit6: return 5
        case digit7: return 6
        case digit8: return 7
        case digit9: return 8
        default: return nil
        }
    }
}

package enum SwitcherKeyDecision: Equatable, Sendable {
    case passThrough
    case cancelAndPassThrough
    case consume
    case triggerAll(reverse: Bool)
    case triggerSameApp(reverse: Bool)
    case step(delta: Int)
    case stepRow(delta: Int)
    case selectAndCommit(index: Int)
    case commit
    case cancel
    case closeSelected
    case minimizeSelected
    case hideSelected
    case quitSelected
}

package enum WindowSwitcherHotkey {
    package static func holdModifier(for shortcut: WindowSwitcherShortcut) -> SwitcherModifierFlags {
        switch shortcut {
        case .commandTab:
            return .command
        case .optionTab:
            return .option
        }
    }

    package static func hasOnlyAllowedTriggerModifiers(
        flags: SwitcherModifierFlags,
        shortcut: WindowSwitcherShortcut
    ) -> Bool {
        let required = holdModifier(for: shortcut)
        guard flags.contains(required) else {
            return false
        }
        let disallowed: SwitcherModifierFlags = switch shortcut {
        case .commandTab:
            [.option, .control]
        case .optionTab:
            [.command, .control]
        }
        return flags.intersection(disallowed).isEmpty
    }

    package static func decideKeyDown(
        keyCode: UInt16,
        flags: SwitcherModifierFlags,
        isActive: Bool,
        settings: WindowSwitcherSettings,
        isAutoRepeat: Bool = false
    ) -> SwitcherKeyDecision {
        guard settings.isEnabled else {
            return .passThrough
        }

        let reverse = flags.contains(.shift)

        if !isActive {
            guard hasOnlyAllowedTriggerModifiers(flags: flags, shortcut: settings.shortcut) else {
                return .passThrough
            }
            if keyCode == SwitcherKeyCode.tab {
                return .triggerAll(reverse: reverse)
            }
            if keyCode == SwitcherKeyCode.grave && settings.sameAppEnabled {
                return .triggerSameApp(reverse: reverse)
            }
            return .passThrough
        }

        // A lost flagsChanged must never turn ordinary typing into a window action.
        guard hasOnlyAllowedTriggerModifiers(flags: flags, shortcut: settings.shortcut) else {
            return .passThrough
        }
        switch keyCode {
        case SwitcherKeyCode.tab, SwitcherKeyCode.grave:
            return .step(delta: reverse ? -1 : 1)
        case SwitcherKeyCode.rightArrow:
            return .step(delta: 1)
        case SwitcherKeyCode.leftArrow:
            return .step(delta: -1)
        case SwitcherKeyCode.downArrow:
            return .stepRow(delta: 1)
        case SwitcherKeyCode.upArrow:
            return .stepRow(delta: -1)
        case SwitcherKeyCode.escape:
            return isAutoRepeat ? .consume : .cancel
        case SwitcherKeyCode.returnKey, SwitcherKeyCode.keypadEnter:
            return isAutoRepeat ? .consume : .commit
        case SwitcherKeyCode.keyW:
            return isAutoRepeat ? .consume : .closeSelected
        case SwitcherKeyCode.keyM:
            return isAutoRepeat ? .consume : .minimizeSelected
        case SwitcherKeyCode.keyH:
            return isAutoRepeat ? .consume : .hideSelected
        case SwitcherKeyCode.keyQ:
            return isAutoRepeat ? .consume : .quitSelected
        default:
            if let digitIndex = SwitcherKeyCode.digitIndex(for: keyCode) {
                return isAutoRepeat ? .consume : .selectAndCommit(index: digitIndex)
            }
            return .passThrough
        }
    }

    package static func shouldCommitOnFlagsChanged(
        flags: SwitcherModifierFlags,
        isActive: Bool,
        shortcut: WindowSwitcherShortcut
    ) -> Bool {
        guard isActive else { return false }
        return !flags.contains(holdModifier(for: shortcut))
    }
}
