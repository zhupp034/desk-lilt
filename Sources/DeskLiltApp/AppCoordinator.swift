import AppKit
import DeskLiltCore
import DeskLiltSystem
import Scroll
import WindowSwitcher

@MainActor
final class AppCoordinator {
    private let store = AppSettingsStore()
    private let workspace = WorkspaceObserver()
    private let scroll: ScrollEventHandler
    private let keyboard: KeyboardEventHandler
    private let taps: EventTapManager
    private let menu: MenuBarController

    init() {
        let scroll = ScrollEventHandler(settings: store.settings.scroll)
        let keyboard = KeyboardEventHandler(settings: store.settings.windowSwitcher)
        self.scroll = scroll
        self.keyboard = keyboard
        taps = EventTapManager(scroll: scroll.consume, keyboard: keyboard.consume)
        menu = MenuBarController(store: store, taps: taps)
    }

    func start() {
        store.onChange = { [weak self] settings in
            guard let self else { return }
            self.scroll.update(settings.scroll)
            self.keyboard.update(settings.windowSwitcher)
            self.applyAppearance(settings.appearance)
            self.taps.configure(TapRequirements(settings))
            self.menu.settingsChanged()
        }
        taps.onInterruption = { [weak self] in self?.resetInput() }
        taps.onStatusChange = { [weak self] status in
            guard let self else { return }
            self.menu.statusChanged(status)
            if status.isKeyboardActive { self.keyboard.onPermissionGranted() }
        }
        workspace.onActivation = { [weak self] pid, bundleID in
            self?.scroll.recordActivation(pid: pid, bundleID: bundleID)
            self?.keyboard.recordActivation(pid: pid)
        }
        workspace.onApplicationsChanged = { [weak self] in
            self?.keyboard.workspaceApplicationsChanged()
        }
        workspace.onActiveSpaceChange = { [weak self] in
            self?.keyboard.workspaceSpaceChanged()
        }
        workspace.onWake = { [weak self] in
            self?.resetInput()
            self?.keyboard.workspaceApplicationsChanged()
            self?.taps.refresh()
        }
        keyboard.start()
        workspace.start()
        taps.configure(TapRequirements(store.settings))
        applyAppearance(store.settings.appearance)
        menu.settingsChanged()
    }

    func showSettings() {
        menu.showSettings()
    }

    private func resetInput() {
        scroll.reset()
        keyboard.reset()
    }

    private func applyAppearance(_ appearance: AppAppearanceSettings) {
        let policy: NSApplication.ActivationPolicy = appearance.showDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != policy {
            _ = NSApp.setActivationPolicy(policy)
        }
    }

    func stop() {
        workspace.stop()
        taps.stop()
        scroll.reset()
        keyboard.stop()
    }
}
