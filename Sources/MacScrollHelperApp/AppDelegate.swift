import AppKit
import MacScrollHelperCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store = ScrollSettingsStore()
    private lazy var tapController = EventTapController { [weak self] in
        self?.store.settings ?? .default
    }

    private var statusItem: NSStatusItem!
    private var menu: NSMenu!
    private var settingsWindowController: SettingsWindowController?

    private let statusMenuItem = NSMenuItem(title: "状态：初始化中…", action: nil, keyEquivalent: "")
    private let permissionMenuItem = NSMenuItem(title: "申请系统权限…", action: #selector(requestPermission), keyEquivalent: "")
    private let enabledMenuItem = NSMenuItem(title: "启用滚轮助手", action: #selector(toggleEnabled), keyEquivalent: "")
    private let reverseVMenuItem = NSMenuItem(title: "反转鼠标垂直滚动", action: #selector(toggleReverseVertical), keyEquivalent: "")
    private let reverseHMenuItem = NSMenuItem(title: "反转鼠标水平滚动", action: #selector(toggleReverseHorizontal), keyEquivalent: "")
    private let smoothMenuItem = NSMenuItem(title: "平滑滚动", action: #selector(toggleSmooth), keyEquivalent: "")
    private let excludeAppMenuItem = NSMenuItem(title: "排除当前应用", action: #selector(toggleExcludeFrontmostApp), keyEquivalent: "")
    private let launchAtLoginMenuItem = NSMenuItem(title: "登录时启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMenu()
        setupStatusItem()

        store.onChange = { [weak self] settings in
            guard let self else { return }
            self.tapController.settingsUpdated(settings)
            self.refreshMenuAndIcon()
            self.settingsWindowController?.syncFromStore()
        }

        tapController.onStatusChange = { [weak self] trusted, active in
            guard let self else { return }
            self.refreshMenuAndIcon(isTrusted: trusted, isTapActive: active)
            self.settingsWindowController?.updateStatus(isTrusted: trusted, isTapActive: active)
        }

        tapController.start()
        refreshMenuAndIcon()
    }

    func applicationWillTerminate(_ notification: Notification) {
        tapController.stop()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshMenuAndIcon()
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = menu
        updateStatusIcon()
    }

    private func setupMenu() {
        menu = NSMenu()
        menu.delegate = self

        statusMenuItem.isEnabled = false
        permissionMenuItem.target = self
        enabledMenuItem.target = self
        reverseVMenuItem.target = self
        reverseHMenuItem.target = self
        smoothMenuItem.target = self
        excludeAppMenuItem.target = self
        launchAtLoginMenuItem.target = self

        let settingsItem = NSMenuItem(title: "偏好设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self

        let quitItem = NSMenuItem(title: "退出 Mac Scroll Helper", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self

        menu.addItem(statusMenuItem)
        menu.addItem(permissionMenuItem)
        menu.addItem(.separator())
        menu.addItem(enabledMenuItem)
        menu.addItem(reverseVMenuItem)
        menu.addItem(reverseHMenuItem)
        menu.addItem(smoothMenuItem)
        menu.addItem(.separator())
        menu.addItem(excludeAppMenuItem)
        menu.addItem(launchAtLoginMenuItem)
        menu.addItem(.separator())
        menu.addItem(settingsItem)
        menu.addItem(quitItem)
    }

    private func updateStatusIcon() {
        guard let button = statusItem?.button else { return }
        let symbolName = store.settings.isEnabled && tapController.isTrusted && tapController.isTapActive
            ? "computermouse.fill"
            : "computermouse"
        if let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Mac Scroll Helper") {
            image.isTemplate = true
            button.image = image
            button.title = ""
        } else {
            button.image = nil
            button.title = "↕︎"
        }
        button.toolTip = store.settings.isEnabled
            ? "Mac Scroll Helper（已启用）"
            : "Mac Scroll Helper（已暂停）"
    }

    private func refreshMenuAndIcon(isTrusted: Bool? = nil, isTapActive: Bool? = nil) {
        let trusted = isTrusted ?? tapController.isTrusted
        let active = isTapActive ?? tapController.isTapActive
        let s = store.settings

        if !trusted {
            statusMenuItem.title = "状态：等待系统权限授权"
            permissionMenuItem.isHidden = false
        } else if !s.isEnabled {
            statusMenuItem.title = "状态：已暂停"
            permissionMenuItem.isHidden = true
        } else if active {
            statusMenuItem.title = "状态：运行中"
            permissionMenuItem.isHidden = true
        } else {
            statusMenuItem.title = "状态：事件监听未激活"
            permissionMenuItem.isHidden = false
        }

        enabledMenuItem.state = s.isEnabled ? .on : .off
        reverseVMenuItem.state = s.reverseVertical ? .on : .off
        reverseHMenuItem.state = s.reverseHorizontal ? .on : .off
        smoothMenuItem.state = s.smoothScrolling ? .on : .off
        launchAtLoginMenuItem.state = LoginItemManager.isEnabled ? .on : .off

        if let frontApp = NSWorkspace.shared.frontmostApplication,
           let bundleID = frontApp.bundleIdentifier,
           bundleID != Bundle.main.bundleIdentifier
        {
            let name = frontApp.localizedName ?? bundleID
            let excluded = s.excludedBundleIDs.contains(bundleID)
            excludeAppMenuItem.title = excluded ? "取消排除：\(name)" : "排除当前应用：\(name)"
            excludeAppMenuItem.representedObject = bundleID
            excludeAppMenuItem.isEnabled = true
        } else {
            excludeAppMenuItem.title = "排除当前应用"
            excludeAppMenuItem.representedObject = nil
            excludeAppMenuItem.isEnabled = false
        }

        updateStatusIcon()
    }

    @objc private func requestPermission() {
        tapController.requestPermissionAndOpenSettings()
    }

    @objc private func toggleEnabled() {
        var next = store.settings
        next.isEnabled.toggle()
        store.settings = next
    }

    @objc private func toggleReverseVertical() {
        var next = store.settings
        next.reverseVertical.toggle()
        store.settings = next
    }

    @objc private func toggleReverseHorizontal() {
        var next = store.settings
        next.reverseHorizontal.toggle()
        store.settings = next
    }

    @objc private func toggleSmooth() {
        var next = store.settings
        next.smoothScrolling.toggle()
        store.settings = next
    }

    @objc private func toggleExcludeFrontmostApp() {
        guard let bundleID = excludeAppMenuItem.representedObject as? String else { return }
        var next = store.settings
        if next.excludedBundleIDs.contains(bundleID) {
            next.excludedBundleIDs.remove(bundleID)
        } else {
            next.excludedBundleIDs.insert(bundleID)
        }
        store.settings = next
    }

    @objc private func toggleLaunchAtLogin() {
        let error = LoginItemManager.setEnabled(!LoginItemManager.isEnabled)
        if let error {
            let alert = NSAlert()
            alert.messageText = "无法更新登录启动设置"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
        refreshMenuAndIcon()
    }

    @objc private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                store: store,
                isTrusted: tapController.isTrusted,
                isTapActive: tapController.isTapActive,
                permissionAction: { [weak self] in
                    self?.tapController.requestPermissionAndOpenSettings()
                }
            )
        }
        settingsWindowController?.syncFromStore()
        settingsWindowController?.updateStatus(isTrusted: tapController.isTrusted, isTapActive: tapController.isTapActive)
        settingsWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
