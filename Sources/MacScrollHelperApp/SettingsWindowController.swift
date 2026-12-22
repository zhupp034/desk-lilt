import AppKit
import MacScrollHelperCore

@MainActor
final class SettingsWindowController: NSWindowController {
    private let store: ScrollSettingsStore
    private let permissionAction: () -> Void
    private var isTrusted: Bool
    private var isTapActive: Bool

    private let statusLabel = NSTextField(labelWithString: "")
    private let enabledCheckbox = NSButton(checkboxWithTitle: "启用滚轮助手", target: nil, action: nil)
    private let reverseVCheckbox = NSButton(checkboxWithTitle: "反转鼠标垂直滚动", target: nil, action: nil)
    private let reverseHCheckbox = NSButton(checkboxWithTitle: "反转鼠标水平滚动", target: nil, action: nil)
    private let smoothCheckbox = NSButton(checkboxWithTitle: "启用平滑滚动", target: nil, action: nil)
    private let launchAtLoginCheckbox = NSButton(checkboxWithTitle: "登录时自动启动", target: nil, action: nil)

    private let stepSlider = NSSlider(value: 42, minValue: 15, maxValue: 100, target: nil, action: nil)
    private let stepValueLabel = NSTextField(labelWithString: "")
    private let durationSlider = NSSlider(value: 0.26, minValue: 0.10, maxValue: 0.60, target: nil, action: nil)
    private let durationValueLabel = NSTextField(labelWithString: "")
    private let boostSlider = NSSlider(value: 1.35, minValue: 1.0, maxValue: 2.5, target: nil, action: nil)
    private let boostValueLabel = NSTextField(labelWithString: "")
    private let permissionButton = NSButton(title: "申请系统权限…", target: nil, action: nil)
    private let resetButton = NSButton(title: "恢复默认", target: nil, action: nil)

    init(
        store: ScrollSettingsStore,
        isTrusted: Bool,
        isTapActive: Bool,
        permissionAction: @escaping () -> Void
    ) {
        self.store = store
        self.isTrusted = isTrusted
        self.isTapActive = isTapActive
        self.permissionAction = permissionAction

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 390, height: 340),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Mac Scroll Helper 设置"
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        buildUI()
        syncFromStore()
        updateStatus(isTrusted: isTrusted, isTapActive: isTapActive)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateStatus(isTrusted: Bool, isTapActive: Bool) {
        self.isTrusted = isTrusted
        self.isTapActive = isTapActive
        if isTrusted && isTapActive {
            statusLabel.stringValue = "状态：运行中（已授权）"
            statusLabel.textColor = .systemGreen
            permissionButton.isHidden = true
        } else {
            statusLabel.stringValue = "状态：等待辅助功能 / 保护覆盖权限"
            statusLabel.textColor = .systemOrange
            permissionButton.isHidden = false
        }
    }

    func syncFromStore() {
        let s = store.settings
        enabledCheckbox.state = s.isEnabled ? .on : .off
        reverseVCheckbox.state = s.reverseVertical ? .on : .off
        reverseHCheckbox.state = s.reverseHorizontal ? .on : .off
        smoothCheckbox.state = s.smoothScrolling ? .on : .off
        launchAtLoginCheckbox.state = LoginItemManager.isEnabled ? .on : .off

        stepSlider.doubleValue = s.stepPixels
        stepValueLabel.stringValue = String(format: "%.0f px", s.stepPixels)

        durationSlider.doubleValue = s.durationSeconds
        durationValueLabel.stringValue = String(format: "%.2f s", s.durationSeconds)

        boostSlider.doubleValue = s.speedBoost
        boostValueLabel.stringValue = String(format: "%.2fx", s.speedBoost)

        let smoothEnabled = s.isEnabled && s.smoothScrolling
        stepSlider.isEnabled = smoothEnabled
        durationSlider.isEnabled = smoothEnabled
        boostSlider.isEnabled = smoothEnabled
    }

    private func buildUI() {
        guard let contentView = window?.contentView else { return }

        [
            enabledCheckbox,
            reverseVCheckbox,
            reverseHCheckbox,
            smoothCheckbox,
            launchAtLoginCheckbox,
        ].forEach { checkbox in
            checkbox.target = self
        }

        enabledCheckbox.action = #selector(toggleChanged)
        reverseVCheckbox.action = #selector(toggleChanged)
        reverseHCheckbox.action = #selector(toggleChanged)
        smoothCheckbox.action = #selector(toggleChanged)
        launchAtLoginCheckbox.action = #selector(loginToggleChanged)

        stepSlider.target = self
        stepSlider.action = #selector(sliderChanged)
        durationSlider.target = self
        durationSlider.action = #selector(sliderChanged)
        boostSlider.target = self
        boostSlider.action = #selector(sliderChanged)

        permissionButton.target = self
        permissionButton.action = #selector(requestPermissionClicked)
        resetButton.target = self
        resetButton.action = #selector(resetClicked)

        statusLabel.font = .systemFont(ofSize: 12, weight: .medium)
        stepValueLabel.alignment = .right
        durationValueLabel.alignment = .right
        boostValueLabel.alignment = .right
        stepValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        durationValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        boostValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        let statusRow = NSStackView(views: [statusLabel, NSView(), permissionButton])
        statusRow.orientation = .horizontal
        statusRow.alignment = .centerY

        let togglesStack = NSStackView(views: [
            enabledCheckbox,
            reverseVCheckbox,
            reverseHCheckbox,
            smoothCheckbox,
            launchAtLoginCheckbox,
        ])
        togglesStack.orientation = .vertical
        togglesStack.alignment = .leading
        togglesStack.spacing = 8

        let grid = NSGridView(views: [
            [NSTextField(labelWithString: "滚动步长"), stepSlider, stepValueLabel],
            [NSTextField(labelWithString: "平滑时长"), durationSlider, durationValueLabel],
            [NSTextField(labelWithString: "连续加速"), boostSlider, boostValueLabel],
        ])
        grid.rowSpacing = 10
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 2).width = 56
        grid.column(at: 1).width = 210

        let hintLabel = NSTextField(wrappingLabelWithString: "提示：触控板和 Cmd/Ctrl 缩放滚轮会自动保留系统原生行为。")
        hintLabel.font = .systemFont(ofSize: 11)
        hintLabel.textColor = .secondaryLabelColor

        let bottomRow = NSStackView(views: [resetButton, NSView()])
        bottomRow.orientation = .horizontal

        let separator1 = NSBox()
        separator1.boxType = .separator
        let separator2 = NSBox()
        separator2.boxType = .separator

        let rootStack = NSStackView(views: [
            statusRow,
            separator1,
            togglesStack,
            separator2,
            grid,
            hintLabel,
            bottomRow,
        ])
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 12
        rootStack.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 18),
            rootStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 20),
            rootStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -20),
            rootStack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -18),
            statusRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            separator1.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            separator2.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            grid.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            hintLabel.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
            bottomRow.widthAnchor.constraint(equalTo: rootStack.widthAnchor),
        ])
    }

    @objc private func toggleChanged() {
        var next = store.settings
        next.isEnabled = enabledCheckbox.state == .on
        next.reverseVertical = reverseVCheckbox.state == .on
        next.reverseHorizontal = reverseHCheckbox.state == .on
        next.smoothScrolling = smoothCheckbox.state == .on
        store.settings = next
        syncFromStore()
    }

    @objc private func sliderChanged() {
        var next = store.settings
        next.stepPixels = stepSlider.doubleValue.rounded()
        next.durationSeconds = (durationSlider.doubleValue * 100.0).rounded() / 100.0
        next.speedBoost = (boostSlider.doubleValue * 20.0).rounded() / 20.0
        store.settings = next
        syncFromStore()
    }

    @objc private func loginToggleChanged() {
        let wantsEnabled = launchAtLoginCheckbox.state == .on
        if let error = LoginItemManager.setEnabled(wantsEnabled) {
            launchAtLoginCheckbox.state = LoginItemManager.isEnabled ? .on : .off
            let alert = NSAlert()
            alert.messageText = "无法更新登录启动设置"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
    }

    @objc private func requestPermissionClicked() {
        permissionAction()
    }

    @objc private func resetClicked() {
        store.resetToDefaults()
        syncFromStore()
    }
}
