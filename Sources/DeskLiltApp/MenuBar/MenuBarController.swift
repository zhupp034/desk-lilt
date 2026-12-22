import AppKit
import DeskLiltCore
import DeskLiltSystem
import WindowSwitcher

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let store: AppSettingsStore
    private let taps: EventTapManager

    init(store: AppSettingsStore, taps: EventTapManager) {
        self.store = store
        self.taps = taps
        super.init()
        setupMenu()
        setupStatusItem()
    }

    private var statusItem: NSStatusItem!
    private var menu: NSMenu!
    private var settingsWindowController: SettingsWindowController?

    private let statusMenuItem = NSMenuItem(title: "状态：初始化中…", action: nil, keyEquivalent: "")
    private let permissionMenuItem = NSMenuItem(title: "申请系统权限…", action: #selector(requestPermission), keyEquivalent: "")
    private let screenRecordingMenuItem = NSMenuItem(title: "授权窗口缩略图权限…", action: #selector(requestScreenRecordingPermission), keyEquivalent: "")
    private let enabledMenuItem = NSMenuItem(title: "启用滚轮增强", action: #selector(toggleEnabled), keyEquivalent: "")
    private let reverseVMenuItem = NSMenuItem(title: "反转鼠标垂直滚动", action: #selector(toggleReverseVertical), keyEquivalent: "")
    private let reverseHMenuItem = NSMenuItem(title: "反转鼠标水平滚动", action: #selector(toggleReverseHorizontal), keyEquivalent: "")
    private let smoothMenuItem = NSMenuItem(title: "平滑滚动", action: #selector(toggleSmooth), keyEquivalent: "")
    private let windowSwitcherMenuItem = NSMenuItem(title: "启用窗口切换（⌘ + Tab）", action: #selector(toggleWindowSwitcher), keyEquivalent: "")
    private let excludeAppMenuItem = NSMenuItem(title: "排除当前应用", action: #selector(toggleExcludeFrontmostApp), keyEquivalent: "")
    private let launchAtLoginMenuItem = NSMenuItem(title: "登录时启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")

    func menuNeedsUpdate(_ menu: NSMenu) {
        taps.refresh()
        refreshMenuAndIcon()
    }

    func settingsChanged() {
        refreshMenuAndIcon()
        settingsWindowController?.syncFromStore()
    }

    func statusChanged(_ status: TapStatus) {
        refreshMenuAndIcon()
        settingsWindowController?.updateStatus(status)
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.menu = menu
        updateStatusIcon()
    }

    private func setupMenu() {
        menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        statusMenuItem.isEnabled = false
        permissionMenuItem.target = self
        screenRecordingMenuItem.target = self
        enabledMenuItem.target = self
        reverseVMenuItem.target = self
        reverseHMenuItem.target = self
        smoothMenuItem.target = self
        windowSwitcherMenuItem.target = self
        excludeAppMenuItem.target = self
        launchAtLoginMenuItem.target = self

        let settingsItem = NSMenuItem(title: "偏好设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self

        let quitItem = NSMenuItem(title: "退出 DeskLilt", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self

        menu.addItem(statusMenuItem)
        menu.addItem(permissionMenuItem)
        menu.addItem(screenRecordingMenuItem)
        menu.addItem(.separator())
        menu.addItem(enabledMenuItem)
        menu.addItem(reverseVMenuItem)
        menu.addItem(reverseHMenuItem)
        menu.addItem(smoothMenuItem)
        menu.addItem(.separator())
        menu.addItem(windowSwitcherMenuItem)
        menu.addItem(.separator())
        menu.addItem(excludeAppMenuItem)
        menu.addItem(launchAtLoginMenuItem)
        menu.addItem(.separator())
        menu.addItem(settingsItem)
        menu.addItem(quitItem)
    }

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let running = taps.status.isScrollActive || taps.status.isKeyboardActive
        if let image = menuBarIcon(running: running) {
            button.image = image
            button.title = ""
        } else {
            button.image = nil
            button.title = "D"
        }
        button.toolTip = "DeskLilt · \(statusMenuItem.title)"
    }

    private func menuBarIcon(running: Bool) -> NSImage? {
        let style = store.settings.appearance.menuBarIconStyle
        let statusSymbol = running ? "square.stack.3d.up.fill" : "square.stack.3d.up"
        switch style {
        case .status:
            return symbolIcon(statusSymbol)
        case .brand:
            return brandIcon() ?? symbolIcon(statusSymbol)
        case .mouse:
            return symbolIcon(running ? "computermouse.fill" : "computermouse")
                ?? symbolIcon(statusSymbol)
        case .window:
            return symbolIcon("macwindow.on.rectangle") ?? symbolIcon(statusSymbol)
        }
    }

    private func symbolIcon(_ name: String) -> NSImage? {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: "DeskLilt") else { return nil }
        image.isTemplate = true
        return image
    }

    private func brandIcon() -> NSImage? {
        let source: NSImage?
        if let url = Bundle.main.url(forResource: "DeskLiltMenuIcon", withExtension: "png") {
            source = NSImage(contentsOf: url)
        } else {
            source = NSImage(named: NSImage.applicationIconName)
        }
        guard let source else { return nil }
        guard let copy = source.copy() as? NSImage else { return source }
        copy.size = NSSize(width: 18, height: 18)
        copy.isTemplate = false
        return copy
    }

    private func refreshMenuAndIcon() {
        let status = taps.status
        let s = store.settings.scroll
        let switcher = store.settings.windowSwitcher
        let needsRetry = TapRequirements(store.settings).needsRetry(status)
        permissionMenuItem.isHidden = !needsRetry || status.isTrusted
        if !s.isEnabled && !switcher.isEnabled {
            statusMenuItem.title = "状态：已暂停"
        } else if !status.isTrusted {
            statusMenuItem.title = "状态：等待系统授权"
        } else if !needsRetry {
            statusMenuItem.title = "状态：运行中"
        } else if status.isScrollActive {
            statusMenuItem.title = "状态：仅滚轮运行，正在重试窗口切换"
        } else if status.isKeyboardActive {
            statusMenuItem.title = "状态：仅窗口切换运行，正在重试滚轮"
        } else {
            statusMenuItem.title = "状态：正在重试事件监听"
        }

        enabledMenuItem.state = s.isEnabled ? .on : .off
        reverseVMenuItem.state = s.reverseVertical ? .on : .off
        reverseHMenuItem.state = s.reverseHorizontal ? .on : .off
        smoothMenuItem.state = s.smoothScrolling ? .on : .off
        windowSwitcherMenuItem.title = "启用窗口切换（\(switcher.shortcut.displayLabel)）"
        windowSwitcherMenuItem.state = switcher.isEnabled ? .on : .off
        screenRecordingMenuItem.isHidden = !switcher.isEnabled
            || !WindowThumbnailService.isSupported || WindowThumbnailService.hasPermission

        switch LoginItemManager.status {
        case .enabled:
            launchAtLoginMenuItem.title = "登录时启动"
            launchAtLoginMenuItem.state = .on
        case .requiresApproval:
            launchAtLoginMenuItem.title = "登录时启动（需系统批准）"
            launchAtLoginMenuItem.state = .mixed
        case .disabled:
            launchAtLoginMenuItem.title = "登录时启动"
            launchAtLoginMenuItem.state = .off
        }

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
        PermissionManager.requestAccessibility()
        taps.refresh()
    }

    @objc private func requestScreenRecordingPermission() {
        WindowThumbnailService.requestPermissionAndOpenSettings()
    }

    @objc private func toggleEnabled() {
        store.settings.scroll.isEnabled.toggle()
    }

    @objc private func toggleReverseVertical() {
        store.settings.scroll.reverseVertical.toggle()
    }

    @objc private func toggleReverseHorizontal() {
        store.settings.scroll.reverseHorizontal.toggle()
    }

    @objc private func toggleSmooth() {
        store.settings.scroll.smoothScrolling.toggle()
    }

    @objc private func toggleWindowSwitcher() {
        store.settings.windowSwitcher.isEnabled.toggle()
    }

    @objc private func toggleExcludeFrontmostApp() {
        guard let bundleID = excludeAppMenuItem.representedObject as? String else { return }
        var next = store.settings
        if next.scroll.excludedBundleIDs.contains(bundleID) {
            next.scroll.excludedBundleIDs.remove(bundleID)
        } else {
            next.scroll.excludedBundleIDs.insert(bundleID)
        }
        store.settings = next
    }

    @objc private func toggleLaunchAtLogin() {
        let wantsEnabled = LoginItemManager.status == .disabled
        switch LoginItemManager.setEnabled(wantsEnabled) {
        case .success(.requiresApproval):
            presentLoginApprovalAlert()
        case .success:
            break
        case let .failure(error):
            presentLoginErrorAlert(error)
        }
        refreshMenuAndIcon()
        settingsWindowController?.syncFromStore()
    }

    private func presentLoginApprovalAlert() {
        let alert = NSAlert()
        alert.messageText = "需要在系统设置中批准登录项"
        alert.informativeText = "请在「系统设置 → 通用 → 登录项与扩展」中允许 DeskLilt 开机启动。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "稍后")
        if alert.runModal() == .alertFirstButtonReturn {
            LoginItemManager.openSystemSettings()
        }
    }

    private func presentLoginErrorAlert(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "无法更新登录启动设置"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    func showSettings() {
        openSettings()
    }

    @objc private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                store: store,
                status: taps.status,
                permissionAction: { [weak self] in
                    self?.requestPermission()
                },
                onLoginItemChanged: { [weak self] in
                    self?.refreshMenuAndIcon()
                }
            )
        }
        taps.refresh()
        settingsWindowController?.syncFromStore()
        settingsWindowController?.updateStatus(taps.status)
        settingsWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
