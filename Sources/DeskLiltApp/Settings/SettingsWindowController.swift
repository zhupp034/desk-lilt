import AppKit
import DeskLiltCore
import DeskLiltSystem
import SwiftUI
import WindowSwitcher

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let model: SettingsModel

    init(
        store: AppSettingsStore,
        status: TapStatus,
        permissionAction: @escaping () -> Void,
        onLoginItemChanged: @escaping () -> Void
    ) {
        let model = SettingsModel(
            store: store, status: status,
            permissionAction: permissionAction, onLoginItemChanged: onLoginItemChanged
        )
        self.model = model
        let host = NSHostingController(rootView: SettingsView(model: model))
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.title = "DeskLilt 设置"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 660, height: 460)
        window.setContentSize(NSSize(width: 760, height: 500))
        window.center()
        window.setFrameAutosaveName("DeskLiltSettings")
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowDidBecomeKey(_ notification: Notification) {
        model.refreshSystemState()
    }

    func syncFromStore() {
        model.syncFromStore()
    }

    func updateStatus(_ status: TapStatus) {
        model.status = status
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    @Published private(set) var settings: AppSettings
    @Published var status: TapStatus
    @Published private(set) var loginStatus = LoginItemManager.status
    @Published private(set) var screenPermission = WindowThumbnailService.hasPermission

    private let store: AppSettingsStore
    private let onLoginItemChanged: () -> Void
    let permissionAction: () -> Void

    init(
        store: AppSettingsStore,
        status: TapStatus,
        permissionAction: @escaping () -> Void,
        onLoginItemChanged: @escaping () -> Void
    ) {
        self.store = store
        self.settings = store.settings
        self.status = status
        self.permissionAction = permissionAction
        self.onLoginItemChanged = onLoginItemChanged
    }

    func syncFromStore() {
        if settings != store.settings {
            settings = store.settings
        } else {
            // Login items and screen access are managed by macOS, outside AppSettings.
            refreshSystemState()
        }
    }

    // Read the latest snapshot on each edit so a menu-bar change is never lost.
    func binding<Value>(_ path: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { self.settings[keyPath: path] },
            set: { value in
                self.store.settings[keyPath: path] = value
                if self.settings != self.store.settings { self.settings = self.store.settings }
            }
        )
    }

    func reset() {
        store.resetToDefaults()
        syncFromStore()
    }

    func refreshSystemState() {
        screenPermission = WindowThumbnailService.hasPermission
        loginStatus = LoginItemManager.status
    }

    func setLoginEnabled(_ enabled: Bool) {
        let result = LoginItemManager.setEnabled(enabled)
        loginStatus = LoginItemManager.status
        onLoginItemChanged()
        switch result {
        case .success(.requiresApproval):
            let alert = NSAlert()
            alert.messageText = "登录项需要系统批准"
            alert.informativeText = "请在「系统设置 → 通用 → 登录项与扩展」中允许 DeskLilt 在登录时启动。"
            alert.addButton(withTitle: "打开系统设置")
            alert.addButton(withTitle: "稍后")
            if alert.runModal() == .alertFirstButtonReturn {
                LoginItemManager.openSystemSettings()
            }
        case .success:
            break
        case .failure(let error):
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "无法更新登录启动设置"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
