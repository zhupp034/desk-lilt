import Foundation
import Testing
import DeskLiltCore
@testable import WindowSwitcher

@Suite("WindowSwitcherCore")
struct WindowSwitcherCoreTests {
    private func makeItem(
        pid: Int32,
        cgID: UInt32?,
        axIndex: Int = 0,
        appName: String,
        title: String,
        isMinimized: Bool = false,
        isHidden: Bool = false,
        zOrder: Int = Int.max
    ) -> SwitcherWindowItem {
        SwitcherWindowItem(
            id: SwitcherWindowID(pid: pid, cgWindowID: cgID, axIndex: axIndex),
            pid: pid,
            bundleID: "com.example.\(appName.lowercased())",
            appName: appName,
            title: title,
            isMinimized: isMinimized,
            isHidden: isHidden,
            zOrder: zOrder
        )
    }

    @Test("Command+Tab and Option+Tab trigger only with matching modifier and no disallowed modifiers")
    func triggerShortcutMatching() {
        var settings = WindowSwitcherSettings.default
        settings.isEnabled = true
        settings.shortcut = .commandTab
        settings.sameAppEnabled = true

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.command],
            isActive: false,
            settings: settings
        ) == .triggerAll(reverse: false))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.command, .shift],
            isActive: false,
            settings: settings
        ) == .triggerAll(reverse: true))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.grave,
            flags: [.command],
            isActive: false,
            settings: settings
        ) == .triggerSameApp(reverse: false))

        // Option+Tab should pass through when shortcut is Command+Tab.
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.option],
            isActive: false,
            settings: settings
        ) == .passThrough)

        // Extra Control modifier should pass through.
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.command, .control],
            isActive: false,
            settings: settings
        ) == .passThrough)

        // Switching shortcut to Option+Tab flips trigger modifier.
        settings.shortcut = .optionTab
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.option],
            isActive: false,
            settings: settings
        ) == .triggerAll(reverse: false))
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.grave,
            flags: [.option, .shift],
            isActive: false,
            settings: settings
        ) == .triggerSameApp(reverse: true))

        // Disabling same-app switcher stops grave trigger.
        settings.sameAppEnabled = false
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.grave,
            flags: [.option],
            isActive: false,
            settings: settings
        ) == .passThrough)

        // Disabling switcher passes everything through.
        settings.isEnabled = false
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.option],
            isActive: false,
            settings: settings
        ) == .passThrough)
    }

    @Test("Active switcher handles navigation, actions, and blocks autorepeat on destructive keys")
    func activeSessionKeyHandling() {
        let settings = WindowSwitcherSettings.default

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.tab,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .step(delta: 1))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.upArrow,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .stepRow(delta: -1))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.downArrow,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .stepRow(delta: 1))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.leftArrow,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .step(delta: -1))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.rightArrow,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .step(delta: 1))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.keyW,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: false
        ) == .closeSelected)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.keyW,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .consume)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.keyM,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: false
        ) == .minimizeSelected)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.keyM,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .consume)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.keyH,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: false
        ) == .hideSelected)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.keyQ,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: false
        ) == .quitSelected)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.escape,
            flags: [.command],
            isActive: true,
            settings: settings
        ) == .cancel)

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.returnKey,
            flags: [.command],
            isActive: true,
            settings: settings
        ) == .commit)
    }

    @Test("FlagsChanged commits only when active and hold modifier is released")
    func flagsChangedCommit() {
        #expect(!WindowSwitcherHotkey.shouldCommitOnFlagsChanged(
            flags: [],
            isActive: false,
            shortcut: .commandTab
        ))
        #expect(!WindowSwitcherHotkey.shouldCommitOnFlagsChanged(
            flags: [.command],
            isActive: true,
            shortcut: .commandTab
        ))
        #expect(!WindowSwitcherHotkey.shouldCommitOnFlagsChanged(
            flags: [.command, .shift],
            isActive: true,
            shortcut: .commandTab
        ))
        #expect(WindowSwitcherHotkey.shouldCommitOnFlagsChanged(
            flags: [.shift],
            isActive: true,
            shortcut: .commandTab
        ))
        #expect(WindowSwitcherHotkey.shouldCommitOnFlagsChanged(
            flags: [],
            isActive: true,
            shortcut: .optionTab
        ))
    }

    @Test("State machine orders on-screen windows by z-order and minimized/hidden windows by app MRU")
    func sortingAndInitialSelection() {
        var machine = WindowSwitcherStateMachine()
        machine.recordAppActivation(pid: 200)
        machine.recordAppActivation(pid: 300)

        let wFront = makeItem(pid: 100, cgID: 10, appName: "Safari", title: "Docs", zOrder: 0)
        let wSecond = makeItem(pid: 200, cgID: 20, appName: "Terminal", title: "zsh", zOrder: 1)
        let wMinRecent = makeItem(pid: 300, cgID: 30, appName: "Notes", title: "Scratch", isMinimized: true)
        let wHiddenOlder = makeItem(pid: 200, cgID: 21, appName: "Terminal", title: "logs", isHidden: true)

        let cmd = machine.trigger(
            mode: .allWindows,
            candidates: [wHiddenOlder, wSecond, wMinRecent, wFront],
            reverse: false,
            includeMinimized: true
        )

        guard case let .show(items, selectedIndex) = cmd else {
            Issue.record("Expected .show command")
            return
        }

        #expect(items.map(\.title) == ["Docs", "zsh", "Scratch", "logs"])
        #expect(selectedIndex == 1)

        // Stepping wraps around cleanly.
        #expect(machine.step(delta: 3) == .updateSelection(selectedIndex: 0))
        #expect(machine.step(delta: -1) == .updateSelection(selectedIndex: 3))

        // Confirm records activation and closes session.
        #expect(machine.confirm() == .commit(item: wHiddenOlder))
        #expect(!machine.isActive)
    }

    @Test("Same-app mode filters candidates and supports reverse trigger")
    func sameAppModeAndReverseTrigger() {
        var machine = WindowSwitcherStateMachine()
        let a1 = makeItem(pid: 100, cgID: 1, appName: "Safari", title: "Tab 1", zOrder: 0)
        let b1 = makeItem(pid: 200, cgID: 2, appName: "Finder", title: "Home", zOrder: 1)
        let a2 = makeItem(pid: 100, cgID: 3, appName: "Safari", title: "Tab 2", zOrder: 2)
        let a3 = makeItem(pid: 100, cgID: 4, appName: "Safari", title: "Tab 3", zOrder: 3)

        let cmd = machine.trigger(
            mode: .sameApp(pid: 100),
            candidates: [a1, b1, a2, a3],
            reverse: true,
            includeMinimized: true
        )

        guard case let .show(items, selectedIndex) = cmd else {
            Issue.record("Expected .show command")
            return
        }

        #expect(items.map(\.title) == ["Tab 1", "Tab 2", "Tab 3"])
        #expect(selectedIndex == 2)
    }

    @Test("Window close, minimize, hide, and quit update items and auto-cancel when empty")
    func windowMutations() {
        var machine = WindowSwitcherStateMachine()
        let w1 = makeItem(pid: 100, cgID: 1, appName: "Safari", title: "One", zOrder: 0)
        let w2 = makeItem(pid: 200, cgID: 2, appName: "Terminal", title: "Two", zOrder: 1)
        let w3 = makeItem(pid: 200, cgID: 3, appName: "Terminal", title: "Three", zOrder: 2)

        _ = machine.trigger(mode: .allWindows, candidates: [w1, w2, w3], reverse: false, includeMinimized: true)
        #expect(machine.selectedItem?.title == "Two")

        // Minimize while keeping minimized visible updates item state in place.
        let minCmd = machine.setWindowMinimized(w2, isMinimized: true, includeMinimized: true)
        guard case let .updateItems(afterMin, selAfterMin) = minCmd else {
            Issue.record("Expected .updateItems")
            return
        }
        #expect(afterMin[selAfterMin].isMinimized == true)

        // Hide when includeMinimized is false removes all windows for that pid.
        let hideCmd = machine.setAppHidden(pid: 200, isHidden: true, includeMinimized: false)
        guard case let .updateItems(afterHide, selAfterHide) = hideCmd else {
            Issue.record("Expected .updateItems after hiding pid 200")
            return
        }
        #expect(afterHide.map(\.title) == ["One"])
        #expect(selAfterHide == 0)

        // Closing the final window auto-cancels the switcher session.
        let closeLastCmd = machine.removeWindow(w1)
        #expect(closeLastCmd == .cancel)
        #expect(!machine.isActive)
    }

    @Test("Cross-space and fullscreen windows stay visible and follow window MRU for Cmd+Tab bounce")
    func crossSpaceAndFullscreenMRUBounce() {
        var machine = WindowSwitcherStateMachine()
        let space1Front = SwitcherWindowItem(
            id: SwitcherWindowID(pid: 100, cgWindowID: 10, axIndex: 0),
            pid: 100,
            bundleID: "com.apple.Terminal",
            appName: "Terminal",
            title: "Shell",
            isOnCurrentSpace: true,
            zOrder: 0
        )
        let space1Back = SwitcherWindowItem(
            id: SwitcherWindowID(pid: 101, cgWindowID: 11, axIndex: 0),
            pid: 101,
            bundleID: "com.apple.finder",
            appName: "Finder",
            title: "Desktop",
            isOnCurrentSpace: true,
            zOrder: 1
        )
        let fullscreenOtherSpace = SwitcherWindowItem(
            id: SwitcherWindowID(pid: 200, cgWindowID: 20, axIndex: 0),
            pid: 200,
            bundleID: "com.apple.Safari",
            appName: "Safari",
            title: "Docs",
            isFullscreen: true,
            isOnCurrentSpace: false,
            zOrder: 5
        )

        // User was on fullscreen Safari, then switched to Terminal on Space 1.
        machine.recordWindowFocus(pid: 200, cgWindowID: 20)
        machine.recordWindowFocus(pid: 100, cgWindowID: 10)

        let cmd = machine.trigger(
            mode: .allWindows,
            candidates: [space1Back, fullscreenOtherSpace, space1Front],
            reverse: false,
            includeMinimized: false
        )

        guard case let .show(items, selectedIndex) = cmd else {
            Issue.record("Expected .show command")
            return
        }

        // Fullscreen window on another Space is preserved even when includeMinimized=false,
        // and ranks right at index 1 so Cmd+Tab bounces directly back to it.
        #expect(items.map(\.title) == ["Shell", "Docs", "Desktop"])
        #expect(selectedIndex == 1)
    }

    @Test("Digit keys 1-9 jump and commit directly without allowing autorepeat")
    func digitQuickCommit() {
        let settings = WindowSwitcherSettings.default
        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.digit3,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: false
        ) == .selectAndCommit(index: 2))

        #expect(WindowSwitcherHotkey.decideKeyDown(
            keyCode: SwitcherKeyCode.digit3,
            flags: [.command],
            isActive: true,
            settings: settings,
            isAutoRepeat: true
        ) == .consume)

        var machine = WindowSwitcherStateMachine()
        let w1 = makeItem(pid: 100, cgID: 1, appName: "Safari", title: "One", zOrder: 0)
        let w2 = makeItem(pid: 200, cgID: 2, appName: "Terminal", title: "Two", zOrder: 1)
        let w3 = makeItem(pid: 300, cgID: 3, appName: "Notes", title: "Three", zOrder: 2)
        _ = machine.trigger(mode: .allWindows, candidates: [w1, w2, w3], reverse: false, includeMinimized: true)

        // Out-of-bounds digit keeps session active.
        #expect(machine.selectAndConfirm(index: 8) == .none)
        #expect(machine.isActive)

        // In-bounds digit commits and closes session.
        #expect(machine.selectAndConfirm(index: 2) == .commit(item: w3))
        #expect(!machine.isActive)
    }

    @Test("Grid row navigation steps vertically by column count and clamps partial final rows")
    func gridRowNavigation() {
        var machine = WindowSwitcherStateMachine()
        let items = (0..<7).map { idx in
            makeItem(pid: Int32(100 + idx), cgID: UInt32(idx + 1), appName: "App\(idx)", title: "Win\(idx)", zOrder: idx)
        }
        // 7 items laid out in 4 columns:
        // Row 0: [0, 1, 2, 3]
        // Row 1: [4, 5, 6]
        _ = machine.trigger(mode: .allWindows, candidates: items, reverse: false, includeMinimized: false)
        #expect(machine.selectedIndex == 1)

        // Down from col 1 -> index 5
        #expect(machine.stepRow(delta: 1, columns: 4) == .updateSelection(selectedIndex: 5))
        // Down again wraps to row 0 col 1 -> index 1
        #expect(machine.stepRow(delta: 1, columns: 4) == .updateSelection(selectedIndex: 1))

        // Move to col 3 (index 3), down to partial row 1 clamps to last item (index 6)
        _ = machine.select(index: 3)
        #expect(machine.stepRow(delta: 1, columns: 4) == .updateSelection(selectedIndex: 6))
        // Up from index 6 (row 1 col 2) -> index 2 (row 0 col 2)
        #expect(machine.stepRow(delta: -1, columns: 4) == .updateSelection(selectedIndex: 2))
    }

    @Test("Refresh short-circuits with .none when items and selection are unchanged")
    func refreshShortCircuitsWhenUnchanged() {
        var machine = WindowSwitcherStateMachine()
        let w1 = makeItem(pid: 100, cgID: 1, appName: "Safari", title: "Docs", zOrder: 0)
        let w2 = makeItem(pid: 200, cgID: 2, appName: "Terminal", title: "zsh", zOrder: 1)

        _ = machine.trigger(mode: .allWindows, candidates: [w1, w2], reverse: false, includeMinimized: false)
        #expect(machine.selectedIndex == 1)

        // Identical candidates should return .none to avoid tearing down cards or restarting thumbnail capture.
        #expect(machine.refresh(candidates: [w1, w2], includeMinimized: false) == .none)

        // Updated title should emit .updateItems while preserving selection on w2.
        let w2Renamed = makeItem(pid: 200, cgID: 2, appName: "Terminal", title: "swift test", zOrder: 1)
        let updated = machine.refresh(candidates: [w1, w2Renamed], includeMinimized: false)
        #expect(updated == .updateItems(items: [w1, w2Renamed], selectedIndex: 1))
    }
}
