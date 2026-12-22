import CoreGraphics
import DeskLiltCore
import Foundation

@MainActor
package final class KeyboardEventHandler {
    private let windowSwitcher = WindowSwitcherController()
    private var keyboardSession = SwitcherKeyboardSession()
    private var displayedSessionID: UInt64 = 0
    private var cachedSettings: WindowSwitcherSettings

    package init(settings: WindowSwitcherSettings) {
        cachedSettings = settings
        windowSwitcher.onSessionActiveChanged = { [weak self] active in
            guard let self, !active else { return }
            self.keyboardSession.finish(ifCurrent: self.displayedSessionID)
        }
    }

    package func start() {
        windowSwitcher.start(enabled: cachedSettings.isEnabled, includeMinimized: cachedSettings.showMinimized)
    }

    package func stop() {
        keyboardSession.invalidate()
        windowSwitcher.stop()
    }

    package func update(_ settings: WindowSwitcherSettings) {
        guard cachedSettings != settings else { return }
        reset()
        cachedSettings = settings
        windowSwitcher.updateConfiguration(enabled: settings.isEnabled, includeMinimized: settings.showMinimized)
    }

    package func onPermissionGranted() {
        windowSwitcher.onPermissionGranted()
    }

    package func recordActivation(pid: pid_t) {
        windowSwitcher.recordAppActivation(pid: pid)
    }

    package func workspaceApplicationsChanged() {
        windowSwitcher.workspaceApplicationsChanged()
    }

    package func workspaceSpaceChanged() {
        windowSwitcher.workspaceSpaceChanged()
    }

    package func consume(_ type: CGEventType, event: CGEvent) -> Bool {
        let flags = Self.switcherModifierFlags(from: event.flags)
        if type == .flagsChanged {
            handleFlagsChangedEvent(flags: flags)
            return false
        }
        guard type == .keyDown else { return false }
        return handleKeyDownEvent(
            keyCode: UInt16(clamping: event.getIntegerValueField(.keyboardEventKeycode)),
            flags: flags,
            isAutoRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        )
    }

    package func reset() {
        keyboardSession.invalidate()
        windowSwitcher.cancelIfActive()
    }

    private func handleKeyDownEvent(
        keyCode: UInt16,
        flags: SwitcherModifierFlags,
        isAutoRepeat: Bool
    ) -> Bool {
        let decision = keyboardSession.keyDown(
            keyCode: keyCode, flags: flags, settings: cachedSettings, isAutoRepeat: isAutoRepeat
        )
        switch decision {
        case .passThrough:
            return false
        case .cancelAndPassThrough:
            windowSwitcher.cancelIfActive()
            return false
        case .consume:
            return true
        default:
            enqueueSwitcherDecision(decision)
            return true
        }
    }

    private func handleFlagsChangedEvent(flags: SwitcherModifierFlags) {
        if keyboardSession.release(flags: flags, shortcut: cachedSettings.shortcut) {
            enqueueSwitcherDecision(.commit)
        }
    }

    private func enqueueSwitcherDecision(_ decision: SwitcherKeyDecision) {
        let generation = keyboardSession.generation
        let sessionID = keyboardSession.sessionID
        let settings = cachedSettings
        DispatchQueue.main.async { [weak self] in
            guard let self, self.keyboardSession.generation == generation else { return }
            self.displayedSessionID = sessionID
            self.windowSwitcher.handleKeyDecision(decision, settings: settings)
        }
    }

    nonisolated private static func switcherModifierFlags(from cgFlags: CGEventFlags) -> SwitcherModifierFlags {
        var result: SwitcherModifierFlags = []
        if cgFlags.contains(.maskCommand) { result.insert(.command) }
        if cgFlags.contains(.maskAlternate) { result.insert(.option) }
        if cgFlags.contains(.maskControl) { result.insert(.control) }
        if cgFlags.contains(.maskShift) { result.insert(.shift) }
        return result
    }
}
