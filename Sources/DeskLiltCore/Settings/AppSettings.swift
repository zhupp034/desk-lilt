public struct AppSettings: Codable, Equatable, Sendable {
    public var scroll: ScrollSettings
    public var windowSwitcher: WindowSwitcherSettings
    public var appearance: AppAppearanceSettings

    public static let `default` = AppSettings()

    public init(
        scroll: ScrollSettings = .default,
        windowSwitcher: WindowSwitcherSettings = .default,
        appearance: AppAppearanceSettings = .default
    ) {
        self.scroll = scroll
        self.windowSwitcher = windowSwitcher
        self.appearance = appearance
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            scroll: try container.decodeIfPresent(ScrollSettings.self, forKey: .scroll) ?? .default,
            windowSwitcher: try container.decodeIfPresent(WindowSwitcherSettings.self, forKey: .windowSwitcher) ?? .default,
            appearance: try container.decodeIfPresent(AppAppearanceSettings.self, forKey: .appearance) ?? .default
        )
    }

    public mutating func normalize() {
        scroll.normalize()
    }
}
