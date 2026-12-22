import Testing
import DeskLiltCore
@testable import WindowSwitcher

@Suite("Window switcher sessions")
struct WindowSwitcherSessionTests {
    private func window(_ id: UInt32, z: Int, local: Bool = true) -> SwitcherWindowItem {
        let pid = Int32(id)
        return SwitcherWindowItem(
            id: .init(pid: pid, cgWindowID: id), pid: pid, bundleID: nil,
            appName: "App", title: String(id), isFullscreen: !local, isOnCurrentSpace: local, zOrder: z
        )
    }

    @Test("Plain typing after a missed modifier release cannot close, quit, hide or minimize")
    func missedRelease() {
        for shortcut in WindowSwitcherShortcut.allCases {
            var settings = WindowSwitcherSettings.default
            settings.shortcut = shortcut
            let held = WindowSwitcherHotkey.holdModifier(for: shortcut)
            for key in [SwitcherKeyCode.keyW, SwitcherKeyCode.keyQ, SwitcherKeyCode.keyH, SwitcherKeyCode.keyM] {
                var input = SwitcherKeyboardSession()
                let trigger = input.keyDown(keyCode: SwitcherKeyCode.tab, flags: held, settings: settings)
                #expect(trigger == .triggerAll(reverse: false))
                let generation = input.generation
                #expect(WindowSwitcherHotkey.decideKeyDown(
                    keyCode: key, flags: [], isActive: true, settings: settings
                ) == .passThrough)
                let result = input.keyDown(keyCode: key, flags: [], settings: settings)
                #expect(result == .cancelAndPassThrough)
                #expect(input.generation != generation)
                #expect(!input.isEngaged)
            }
        }
    }

    @Test("Tap reset invalidates enqueued work, quick release commits once and old UI cannot end a new session")
    func inputLifecycle() {
        var input = SwitcherKeyboardSession()
        _ = input.keyDown(keyCode: SwitcherKeyCode.tab, flags: .command, settings: .default)
        let generation = input.generation
        input.invalidate()
        #expect(generation != input.generation)
        let staleRelease = input.release(flags: [], shortcut: .commandTab)
        #expect(!staleRelease)
        _ = input.keyDown(keyCode: SwitcherKeyCode.tab, flags: .command, settings: .default)
        let oldSession = input.sessionID
        let quickRelease = input.release(flags: [], shortcut: .commandTab)
        let duplicate = input.release(flags: [], shortcut: .commandTab)
        #expect(quickRelease && !duplicate)
        _ = input.keyDown(keyCode: SwitcherKeyCode.tab, flags: .command, settings: .default)
        input.finish(ifCurrent: oldSession)
        #expect(input.isEngaged)
        input.finish(ifCurrent: input.sessionID)
        #expect(!input.isEngaged)
    }

    @Test("Cold scan remembers navigation and release but never replays a destructive action")
    func pendingKeys() {
        var pending = PendingWindowScan()
        for decision: SwitcherKeyDecision in [.step(delta: 1), .quitSelected, .closeSelected,
                                             .minimizeSelected, .hideSelected, .commit, .step(delta: 1)] {
            pending.record(decision)
        }
        #expect(pending.decisions == [.step(delta: 1), .commit])
    }

    @Test("Missing new front window forces rescan and keeps the previous window as target")
    func missingFrontWindow() {
        let front = window(1, z: 0)
        let a = window(2, z: 1)
        let b = window(3, z: 2)
        let cached = [a, b].map { DiscoveredWindow(item: $0, axHandle: nil) }
        #expect(PendingWindowScan.needsFreshSnapshot([], frontID: nil))
        #expect(PendingWindowScan.needsFreshSnapshot(cached, frontID: 1))
        #expect(!PendingWindowScan.needsFreshSnapshot(cached, frontID: 2))
        for candidates in [[front, a, b], [a, b]] {
            var machine = WindowSwitcherStateMachine()
            _ = machine.trigger(mode: .allWindows, candidates: candidates, reverse: false,
                                includeMinimized: false, frontWindowID: 1)
            #expect(machine.selectedItem == a)
        }
    }

    @Test("Mixed Space order is independent of AX enumeration even when z-order and MRU disagree")
    func stableMRU() {
        let f = window(1, z: 0)
        let a = window(2, z: 1)
        let b = window(3, z: 2)
        let c = window(4, z: 3, local: false)
        var machine = WindowSwitcherStateMachine()
        for w in [a, c, b, f] { machine.recordWindowActivation(item: w) }
        for input in [[f, a, b, c], [f, b, c, a], [f, c, a, b], [f, c, b, a], [f, b, a, c], [f, a, c, b]] {
            let ordered = machine.sortAndFilter(candidates: input, mode: .allWindows, includeMinimized: false)
            #expect(ordered == [f, c, a, b])
        }
    }

    @Test("Releasing after M or H leaves the window inactive until explicit reselection")
    func keepInactive() {
        let f = window(1, z: 0)
        let a = window(2, z: 1)
        for hide in [true, false] {
            var machine = WindowSwitcherStateMachine()
            _ = machine.trigger(mode: .allWindows, candidates: [f, a], reverse: false, includeMinimized: true)
            if hide {
                _ = machine.setAppHidden(pid: a.pid, isHidden: true, includeMinimized: true)
            } else {
                _ = machine.setWindowMinimized(a, isMinimized: true, includeMinimized: true)
            }
            var reselected = machine
            _ = reselected.step(delta: 1)
            #expect(reselected.confirm() == .commit(item: f))
            #expect(machine.confirm() == .cancel)
            #expect(!machine.isActive)
        }
    }
}
