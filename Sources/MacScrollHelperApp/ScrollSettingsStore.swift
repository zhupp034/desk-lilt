import Foundation
import MacScrollHelperCore

@MainActor
public final class ScrollSettingsStore {
    private static let defaultsKey = "io.github.zhupp034.mac-scroll-helper.settings.v1"
    private let defaults: UserDefaults

    public var settings: ScrollSettings {
        didSet {
            var normalized = settings
            normalized.normalize()
            if normalized != settings {
                settings = normalized
                return
            }
            save()
            onChange?(settings)
        }
    }

    public var onChange: ((ScrollSettings) -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey),
           var decoded = try? JSONDecoder().decode(ScrollSettings.self, from: data)
        {
            decoded.normalize()
            self.settings = decoded
        } else {
            self.settings = .default
        }
    }

    public func resetToDefaults() {
        var next = ScrollSettings.default
        next.excludedBundleIDs = settings.excludedBundleIDs
        settings = next
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(settings) else {
            return
        }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
