public struct AppSettings: Codable, Equatable, Sendable {
    public var scroll: ScrollSettings
    public var windowSwitcher: WindowSwitcherSettings

    public static let `default` = AppSettings()

    public init(scroll: ScrollSettings = .default, windowSwitcher: WindowSwitcherSettings = .default) {
        self.scroll = scroll
        self.windowSwitcher = windowSwitcher
    }

    public mutating func normalize() {
        scroll.normalize()
    }
}
