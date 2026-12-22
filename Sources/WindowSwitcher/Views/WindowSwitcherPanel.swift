import AppKit

private final class InteractiveGridView: NSView {
    override var isFlipped: Bool { true }

    var onHoverPoint: ((NSPoint) -> Void)?
    private var trackingArea: NSTrackingArea?
    private var pointerAnchor: NSPoint?
    private var hoverUnlocked: Bool = false

    func resetHoverGate() {
        pointerAnchor = NSEvent.mouseLocation
        hoverUnlocked = false
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if !hoverUnlocked {
            let current = NSEvent.mouseLocation
            if let anchor = pointerAnchor {
                let moved = hypot(current.x - anchor.x, current.y - anchor.y)
                guard moved >= 4 else { return }
            }
            hoverUnlocked = true
        }
        let point = convert(event.locationInWindow, from: nil)
        onHoverPoint?(point)
    }
}

private final class NonActivatingSwitcherPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class WindowSwitcherPanel: NSObject {
    private static let cardWidth: CGFloat = 220
    private static let cardHeight: CGFloat = 166
    private static let cardSpacing: CGFloat = 12
    private static let gridPadding: CGFloat = 14
    private static let maxVisibleRows = 3
    private static let headerHeight: CGFloat = 28
    private static let footerHeight: CGFloat = 30

    private let panel: NonActivatingSwitcherPanel
    private let visualEffectView = NSVisualEffectView()
    private let headerTitleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")

    private let scrollView = NSScrollView()
    private let gridView = InteractiveGridView()

    private let selectedDetailLabel = NSTextField(labelWithString: "")
    private let footerHintLabel = NSTextField(labelWithString: "←→↑↓ 选择 · 1-9 直达 · W 关闭 · M 最小化 · Q 退出 · Esc 取消")
    private let screenPermissionButton = NSButton(title: "开启缩略图权限…", target: nil, action: nil)

    private static let maxPooledCards = 18

    private var rows: [SwitcherRowViewModel] = []
    private var cardViews: [SwitcherCardView] = []
    private var recycledCardPool: [SwitcherCardView] = []
    private var selectedIndex: Int = 0
    private(set) var currentColumnCount: Int = 1

    var onHoverSelect: ((Int) -> Void)?
    var onClickCommit: ((Int) -> Void)?
    var onClickCloseRow: ((Int) -> Void)?
    var onRequestScreenPermission: (() -> Void)?

    var isVisible: Bool {
        panel.isVisible
    }

    var windowFrame: NSRect {
        panel.frame
    }

    var prioritizedWindowIDs: [UInt32] {
        Self.captureOrder(
            cards: cardViews.map { ($0.cgWindowID, $0.frame) },
            selectedIndex: selectedIndex,
            visibleRect: scrollView.documentVisibleRect
        )
    }

    static func captureOrder(
        cards: [(id: UInt32?, frame: CGRect)],
        selectedIndex: Int,
        visibleRect: CGRect
    ) -> [UInt32] {
        var visible: [UInt32] = []
        var remaining: [UInt32] = []
        if cards.indices.contains(selectedIndex), let selected = cards[selectedIndex].id {
            visible.append(selected)
        }
        for card in cards {
            guard let id = card.id else { continue }
            if visibleRect.intersects(card.frame) {
                visible.append(id)
            } else {
                remaining.append(id)
            }
        }
        var seen = Set<UInt32>()
        return (visible + remaining).filter { seen.insert($0).inserted }
    }

    override init() {
        panel = NonActivatingSwitcherPanel(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 240),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()
        configurePanel()
        buildUI()
    }

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
    }

    private func buildUI() {
        visualEffectView.material = .hudWindow
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active
        visualEffectView.wantsLayer = true
        visualEffectView.layer?.cornerRadius = 18
        visualEffectView.layer?.masksToBounds = true
        visualEffectView.layer?.borderWidth = 1.0
        visualEffectView.translatesAutoresizingMaskIntoConstraints = true
        visualEffectView.autoresizingMask = [.width, .height]
        visualEffectView.frame = panel.contentLayoutRect

        headerTitleLabel.font = .systemFont(ofSize: 11.5, weight: .semibold)
        headerTitleLabel.textColor = .secondaryLabelColor
        headerTitleLabel.translatesAutoresizingMaskIntoConstraints = false

        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countLabel.textColor = .tertiaryLabelColor
        countLabel.alignment = .right
        countLabel.translatesAutoresizingMaskIntoConstraints = false

        let headerView = NSView()
        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(headerTitleLabel)
        headerView.addSubview(countLabel)

        let topDivider = NSView()
        topDivider.wantsLayer = true
        topDivider.layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.30).cgColor
        topDivider.translatesAutoresizingMaskIntoConstraints = false

        gridView.onHoverPoint = { [weak self] point in
            self?.handleHover(at: point)
        }

        scrollView.documentView = gridView
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let bottomDivider = NSView()
        bottomDivider.wantsLayer = true
        bottomDivider.layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.28).cgColor
        bottomDivider.translatesAutoresizingMaskIntoConstraints = false

        selectedDetailLabel.font = .systemFont(ofSize: 11.5, weight: .medium)
        selectedDetailLabel.textColor = .labelColor
        selectedDetailLabel.lineBreakMode = .byTruncatingTail
        selectedDetailLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        selectedDetailLabel.translatesAutoresizingMaskIntoConstraints = false

        footerHintLabel.font = .systemFont(ofSize: 10.5, weight: .regular)
        footerHintLabel.textColor = .tertiaryLabelColor
        footerHintLabel.alignment = .right
        footerHintLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        footerHintLabel.translatesAutoresizingMaskIntoConstraints = false

        screenPermissionButton.controlSize = .mini
        screenPermissionButton.bezelStyle = .rounded
        screenPermissionButton.target = self
        screenPermissionButton.action = #selector(screenPermissionClicked)
        screenPermissionButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        screenPermissionButton.translatesAutoresizingMaskIntoConstraints = false

        let footerTrailing = NSStackView(views: [footerHintLabel, screenPermissionButton])
        footerTrailing.orientation = .horizontal
        footerTrailing.alignment = .centerY
        footerTrailing.spacing = 8
        footerTrailing.translatesAutoresizingMaskIntoConstraints = false

        let footerView = NSView()
        footerView.translatesAutoresizingMaskIntoConstraints = false
        footerView.addSubview(selectedDetailLabel)
        footerView.addSubview(footerTrailing)

        visualEffectView.addSubview(headerView)
        visualEffectView.addSubview(topDivider)
        visualEffectView.addSubview(scrollView)
        visualEffectView.addSubview(bottomDivider)
        visualEffectView.addSubview(footerView)

        panel.contentView = visualEffectView

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: visualEffectView.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: Self.headerHeight),

            headerTitleLabel.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 16),
            headerTitleLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),

            countLabel.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -16),
            countLabel.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),

            topDivider.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            topDivider.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            topDivider.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            topDivider.heightAnchor.constraint(equalToConstant: 0.5),

            scrollView.topAnchor.constraint(equalTo: topDivider.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomDivider.topAnchor),

            bottomDivider.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            bottomDivider.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            bottomDivider.bottomAnchor.constraint(equalTo: footerView.topAnchor),
            bottomDivider.heightAnchor.constraint(equalToConstant: 0.5),

            footerView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
            footerView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
            footerView.bottomAnchor.constraint(equalTo: visualEffectView.bottomAnchor),
            footerView.heightAnchor.constraint(equalToConstant: Self.footerHeight),

            selectedDetailLabel.leadingAnchor.constraint(equalTo: footerView.leadingAnchor, constant: 16),
            selectedDetailLabel.trailingAnchor.constraint(lessThanOrEqualTo: footerTrailing.leadingAnchor, constant: -12),
            selectedDetailLabel.centerYAnchor.constraint(equalTo: footerView.centerYAnchor),

            footerTrailing.trailingAnchor.constraint(equalTo: footerView.trailingAnchor, constant: -16),
            footerTrailing.centerYAnchor.constraint(equalTo: footerView.centerYAnchor),
        ])
    }

    func show(
        rows: [SwitcherRowViewModel],
        selectedIndex: Int,
        modeTitle: String,
        hasScreenPermission: Bool
    ) {
        self.rows = rows
        self.selectedIndex = clampIndex(selectedIndex, count: rows.count)
        headerTitleLabel.stringValue = modeTitle
        countLabel.stringValue = "\(rows.count) 个活动窗口"
        updateFooterPermissionState(hasScreenPermission: hasScreenPermission)

        updateBorderColor()
        rebuildGridAndLayout()
        updateSelectedDetailText()
        scrollSelectedCardIntoView()
        gridView.resetHoverGate()

        panel.orderFrontRegardless()
    }

    func updateItems(
        rows: [SwitcherRowViewModel],
        selectedIndex: Int,
        modeTitle: String,
        hasScreenPermission: Bool
    ) {
        self.rows = rows
        self.selectedIndex = clampIndex(selectedIndex, count: rows.count)
        headerTitleLabel.stringValue = modeTitle
        countLabel.stringValue = "\(rows.count) 个活动窗口"
        updateFooterPermissionState(hasScreenPermission: hasScreenPermission)

        rebuildGridAndLayout()
        updateSelectedDetailText()
        scrollSelectedCardIntoView()
    }

    func updateSelection(selectedIndex: Int) {
        let clamped = clampIndex(selectedIndex, count: rows.count)
        let previous = self.selectedIndex
        self.selectedIndex = clamped

        if previous >= 0, previous < cardViews.count {
            cardViews[previous].setSelected(false)
        }
        if clamped >= 0, clamped < cardViews.count {
            cardViews[clamped].setSelected(true)
        }
        updateSelectedDetailText()
        scrollSelectedCardIntoView()
    }

    /// Updates a single card's thumbnail image in place without relayout or flicker.
    func updateThumbnail(for cgWindowID: UInt32, image: NSImage) {
        for idx in rows.indices where rows[idx].item.id.cgWindowID == cgWindowID {
            rows[idx].thumbnail = image
            if idx < cardViews.count {
                cardViews[idx].setThumbnail(image)
            }
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        rows = []
        selectedIndex = 0
        recycleAllCards()
    }

    private func recycleAllCards() {
        for card in cardViews {
            card.removeFromSuperview()
            card.setThumbnail(nil)
            if recycledCardPool.count < Self.maxPooledCards {
                recycledCardPool.append(card)
            }
        }
        cardViews.removeAll(keepingCapacity: true)
    }

    private func dequeueCard(frame: NSRect) -> SwitcherCardView {
        if let reused = recycledCardPool.popLast() {
            reused.frame = frame
            return reused
        }
        return SwitcherCardView(frame: frame)
    }

    // MARK: - Grid Layout & Positioning

    private func rebuildGridAndLayout() {
        recycleAllCards()

        let targetScreen = screenContainingPointer() ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let maxPanelWidth = min(1380, floor(visibleFrame.width * 0.88))
        let usableGridWidth = max(Self.cardWidth, maxPanelWidth - Self.gridPadding * 2)
        let maxColumns = max(1, Int(floor((usableGridWidth + Self.cardSpacing) / (Self.cardWidth + Self.cardSpacing))))

        let itemCount = max(1, rows.count)
        let columns = max(1, min(itemCount, maxColumns))
        self.currentColumnCount = columns

        let totalRows = max(1, (rows.count + columns - 1) / columns)
        let visibleRows = min(Self.maxVisibleRows, totalRows)

        let gridContentWidth = CGFloat(columns) * Self.cardWidth
            + CGFloat(max(0, columns - 1)) * Self.cardSpacing
            + Self.gridPadding * 2
        // Keep a comfortable minimum panel width when only 1-2 windows are open so footer hints fit cleanly.
        let panelWidth = max(min(540, maxPanelWidth), gridContentWidth)
        let horizontalOffset = floor((panelWidth - gridContentWidth) / 2.0)

        let gridContentHeight = CGFloat(totalRows) * Self.cardHeight
            + CGFloat(max(0, totalRows - 1)) * Self.cardSpacing
            + Self.gridPadding * 2

        let visibleGridHeight = CGFloat(visibleRows) * Self.cardHeight
            + CGFloat(max(0, visibleRows - 1)) * Self.cardSpacing
            + Self.gridPadding * 2

        let totalPanelHeight = Self.headerHeight + Self.footerHeight + 1 + visibleGridHeight

        let x = visibleFrame.midX - (panelWidth / 2.0)
        let y = visibleFrame.midY - (totalPanelHeight / 2.0) + min(36, visibleFrame.height * 0.04)
        let clampedY = max(visibleFrame.minY + 24, min(y, visibleFrame.maxY - totalPanelHeight - 24))

        panel.setFrame(NSRect(x: floor(x), y: floor(clampedY), width: panelWidth, height: totalPanelHeight), display: true)
        visualEffectView.frame = NSRect(x: 0, y: 0, width: panelWidth, height: totalPanelHeight)
        gridView.frame = NSRect(x: 0, y: 0, width: panelWidth, height: max(visibleGridHeight, gridContentHeight))

        for (index, model) in rows.enumerated() {
            let row = index / columns
            let col = index % columns
            let cardX = horizontalOffset + Self.gridPadding + CGFloat(col) * (Self.cardWidth + Self.cardSpacing)
            let cardY = Self.gridPadding + CGFloat(row) * (Self.cardHeight + Self.cardSpacing)

            let card = dequeueCard(frame: NSRect(
                x: cardX,
                y: cardY,
                width: Self.cardWidth,
                height: Self.cardHeight
            ))
            card.onClickCard = { [weak self] idx in
                self?.onClickCommit?(idx)
            }
            card.onClickClose = { [weak self] idx in
                self?.onClickCloseRow?(idx)
            }
            card.configure(with: model, index: index, isSelected: index == selectedIndex)
            gridView.addSubview(card)
            cardViews.append(card)
        }
    }

    private func handleHover(at point: NSPoint) {
        for card in cardViews where card.frame.contains(point) {
            if card.cardIndex != selectedIndex {
                onHoverSelect?(card.cardIndex)
            }
            return
        }
    }

    private func scrollSelectedCardIntoView() {
        guard selectedIndex >= 0, selectedIndex < cardViews.count else { return }
        visualEffectView.layoutSubtreeIfNeeded()
        let targetRect = cardViews[selectedIndex].frame.insetBy(dx: 0, dy: -Self.gridPadding)
        gridView.scrollToVisible(targetRect)
    }

    private func updateSelectedDetailText() {
        guard selectedIndex >= 0, selectedIndex < rows.count else {
            selectedDetailLabel.stringValue = ""
            return
        }
        let item = rows[selectedIndex].item
        if item.displayTitle.caseInsensitiveCompare(item.appName) == .orderedSame {
            selectedDetailLabel.stringValue = item.appName
        } else {
            selectedDetailLabel.stringValue = "\(item.appName) — \(item.displayTitle)"
        }
    }

    private func updateFooterPermissionState(hasScreenPermission: Bool) {
        guard WindowThumbnailService.isSupported else {
            screenPermissionButton.isHidden = true
            footerHintLabel.stringValue = "当前显示应用图标，缩略图需 macOS 14 或更高版本"
            return
        }
        screenPermissionButton.isHidden = hasScreenPermission
        if hasScreenPermission {
            footerHintLabel.stringValue = "←→↑↓ 选择 · 1-9 直达 · W 关闭 · M 最小化 · Q 退出 · Esc 取消"
        } else {
            footerHintLabel.stringValue = "未授权录屏，当前显示应用图标"
        }
    }

    private func updateBorderColor() {
        let isDark = visualEffectView.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        visualEffectView.layer?.borderColor = isDark
            ? NSColor.white.withAlphaComponent(0.16).cgColor
            : NSColor.black.withAlphaComponent(0.12).cgColor
    }

    private func screenContainingPointer() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
    }

    private func clampIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return max(0, min(index, count - 1))
    }

    @objc private func screenPermissionClicked() {
        onRequestScreenPermission?()
    }
}
