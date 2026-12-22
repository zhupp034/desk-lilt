import AppKit

struct SwitcherRowViewModel {
    let item: SwitcherWindowItem
    let icon: NSImage?
    var thumbnail: NSImage?
}

final class SwitcherCardView: NSView {
    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let indexLabel = NSTextField(labelWithString: "")
    private let closeButton = NSButton()

    private let previewFrameView = NSView()
    private let thumbnailImageView = NSImageView()
    private let fallbackIconView = NSImageView()
    private let fallbackAppLabel = NSTextField(labelWithString: "")
    private let badgeContainer = NSView()
    private let badgeLabel = NSTextField(labelWithString: "")

    private(set) var cardIndex: Int = 0
    private(set) var cgWindowID: UInt32?
    private var isSelectedCard: Bool = false
    private var isDimmedCard: Bool = false

    var onClickCard: ((Int) -> Void)?
    var onClickClose: ((Int) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
        setupViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = .systemFont(ofSize: 12, weight: .medium)
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        indexLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
        indexLabel.alignment = .center
        indexLabel.wantsLayer = true
        indexLabel.layer?.cornerRadius = 4
        indexLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.isBordered = false
        closeButton.bezelStyle = .inline
        closeButton.imagePosition = .imageOnly
        closeButton.target = self
        closeButton.action = #selector(closeClicked)
        closeButton.toolTip = "关闭窗口 (W)"
        if let symbol = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "关闭窗口") {
            let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .regular)
            closeButton.image = symbol.withSymbolConfiguration(config)
        } else {
            closeButton.title = "×"
        }
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        previewFrameView.wantsLayer = true
        previewFrameView.layer?.cornerRadius = 8
        previewFrameView.layer?.masksToBounds = true
        previewFrameView.layer?.borderWidth = 0.5
        previewFrameView.translatesAutoresizingMaskIntoConstraints = false

        thumbnailImageView.imageScaling = .scaleProportionallyUpOrDown
        thumbnailImageView.imageAlignment = .alignCenter
        thumbnailImageView.translatesAutoresizingMaskIntoConstraints = false

        fallbackIconView.imageScaling = .scaleProportionallyUpOrDown
        fallbackIconView.translatesAutoresizingMaskIntoConstraints = false

        fallbackAppLabel.font = .systemFont(ofSize: 11, weight: .medium)
        fallbackAppLabel.textColor = .secondaryLabelColor
        fallbackAppLabel.alignment = .center
        fallbackAppLabel.lineBreakMode = .byTruncatingTail
        fallbackAppLabel.maximumNumberOfLines = 1
        fallbackAppLabel.translatesAutoresizingMaskIntoConstraints = false

        let fallbackStack = NSStackView(views: [fallbackIconView, fallbackAppLabel])
        fallbackStack.orientation = .vertical
        fallbackStack.alignment = .centerX
        fallbackStack.spacing = 6
        fallbackStack.translatesAutoresizingMaskIntoConstraints = false

        badgeContainer.wantsLayer = true
        badgeContainer.layer?.cornerRadius = 4.5
        badgeContainer.translatesAutoresizingMaskIntoConstraints = false

        badgeLabel.font = .systemFont(ofSize: 9.5, weight: .semibold)
        badgeLabel.alignment = .center
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badgeContainer.addSubview(badgeLabel)

        previewFrameView.addSubview(thumbnailImageView)
        previewFrameView.addSubview(fallbackStack)
        previewFrameView.addSubview(badgeContainer)

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(indexLabel)
        addSubview(closeButton)
        addSubview(previewFrameView)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            closeButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            closeButton.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 18),
            closeButton.heightAnchor.constraint(equalToConstant: 18),

            indexLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            indexLabel.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),
            indexLabel.widthAnchor.constraint(equalToConstant: 16),
            indexLabel.heightAnchor.constraint(equalToConstant: 15),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor, constant: -6),
            titleLabel.centerYAnchor.constraint(equalTo: iconView.centerYAnchor),

            previewFrameView.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 7),
            previewFrameView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            previewFrameView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            previewFrameView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),

            thumbnailImageView.topAnchor.constraint(equalTo: previewFrameView.topAnchor, constant: 2),
            thumbnailImageView.leadingAnchor.constraint(equalTo: previewFrameView.leadingAnchor, constant: 2),
            thumbnailImageView.trailingAnchor.constraint(equalTo: previewFrameView.trailingAnchor, constant: -2),
            thumbnailImageView.bottomAnchor.constraint(equalTo: previewFrameView.bottomAnchor, constant: -2),

            fallbackIconView.widthAnchor.constraint(equalToConstant: 44),
            fallbackIconView.heightAnchor.constraint(equalToConstant: 44),

            fallbackStack.centerXAnchor.constraint(equalTo: previewFrameView.centerXAnchor),
            fallbackStack.centerYAnchor.constraint(equalTo: previewFrameView.centerYAnchor),
            fallbackStack.leadingAnchor.constraint(greaterThanOrEqualTo: previewFrameView.leadingAnchor, constant: 10),
            fallbackStack.trailingAnchor.constraint(lessThanOrEqualTo: previewFrameView.trailingAnchor, constant: -10),

            badgeContainer.topAnchor.constraint(equalTo: previewFrameView.topAnchor, constant: 6),
            badgeContainer.trailingAnchor.constraint(equalTo: previewFrameView.trailingAnchor, constant: -6),

            badgeLabel.leadingAnchor.constraint(equalTo: badgeContainer.leadingAnchor, constant: 5),
            badgeLabel.trailingAnchor.constraint(equalTo: badgeContainer.trailingAnchor, constant: -5),
            badgeLabel.topAnchor.constraint(equalTo: badgeContainer.topAnchor, constant: 2),
            badgeLabel.bottomAnchor.constraint(equalTo: badgeContainer.bottomAnchor, constant: -2),
        ])
    }

    func configure(with viewModel: SwitcherRowViewModel, index: Int, isSelected: Bool) {
        let item = viewModel.item
        self.cardIndex = index
        self.cgWindowID = item.id.cgWindowID
        self.isDimmedCard = item.isMinimized || item.isHidden

        iconView.image = viewModel.icon
        iconView.alphaValue = isDimmedCard ? 0.55 : 1.0
        titleLabel.stringValue = item.displayTitle
        toolTip = item.displayTitle == item.appName
            ? item.appName
            : "\(item.appName) — \(item.displayTitle)"

        if index < 9 {
            indexLabel.stringValue = "\(index + 1)"
        } else {
            indexLabel.stringValue = ""
        }

        fallbackIconView.image = viewModel.icon
        fallbackAppLabel.stringValue = item.appName

        setThumbnail(viewModel.thumbnail)

        let badgeText: String? = if item.isMinimized {
            "最小化"
        } else if item.isHidden {
            "已隐藏"
        } else if item.isFullscreen {
            "全屏"
        } else {
            nil
        }

        if let badgeText {
            badgeContainer.isHidden = false
            badgeLabel.stringValue = badgeText
        } else {
            badgeContainer.isHidden = true
            badgeLabel.stringValue = ""
        }

        setSelected(isSelected)
    }

    func setThumbnail(_ image: NSImage?) {
        if let image {
            thumbnailImageView.image = image
            thumbnailImageView.isHidden = false
            fallbackIconView.superview?.isHidden = true
        } else {
            thumbnailImageView.image = nil
            thumbnailImageView.isHidden = true
            fallbackIconView.superview?.isHidden = false
        }
    }

    func setSelected(_ selected: Bool) {
        self.isSelectedCard = selected
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        titleLabel.font = .systemFont(ofSize: 12, weight: selected ? .semibold : .medium)
        closeButton.isHidden = !selected
        indexLabel.isHidden = selected || cardIndex >= 9

        if selected {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.28 : 0.18).cgColor
            layer?.borderWidth = 2.2
            layer?.borderColor = NSColor.controlAccentColor.cgColor
            titleLabel.textColor = .labelColor
            closeButton.contentTintColor = .secondaryLabelColor
        } else {
            layer?.backgroundColor = (isDark ? NSColor.white.withAlphaComponent(0.05) : NSColor.black.withAlphaComponent(0.035)).cgColor
            layer?.borderWidth = 0.75
            layer?.borderColor = (isDark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.07)).cgColor
            titleLabel.textColor = isDimmedCard ? .secondaryLabelColor : .labelColor
            indexLabel.textColor = .tertiaryLabelColor
            indexLabel.layer?.backgroundColor = (isDark ? NSColor.white.withAlphaComponent(0.08) : NSColor.black.withAlphaComponent(0.06)).cgColor
        }

        previewFrameView.layer?.backgroundColor = (isDark
            ? NSColor.black.withAlphaComponent(0.32)
            : NSColor.black.withAlphaComponent(0.06)).cgColor
        previewFrameView.layer?.borderColor = (isDark
            ? NSColor.white.withAlphaComponent(0.10)
            : NSColor.black.withAlphaComponent(0.09)).cgColor

        badgeContainer.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.62).cgColor
        badgeLabel.textColor = .white
    }

    override func mouseDown(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if !closeButton.isHidden && closeButton.frame.insetBy(dx: -4, dy: -4).contains(loc) {
            closeClicked()
            return
        }
        onClickCard?(cardIndex)
    }

    @objc private func closeClicked() {
        onClickClose?(cardIndex)
    }
}
