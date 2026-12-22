import Foundation

public struct ScrollSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var reverseVertical: Bool
    public var reverseHorizontal: Bool
    public var smoothScrolling: Bool
    /// Base pixels per discrete scroll wheel notch.
    public var stepPixels: Double
    /// Higher values create a longer, softer glide (in seconds, ~0.10...0.60).
    public var durationSeconds: Double
    /// Mild boost applied when rapid same-direction wheel notches arrive.
    public var speedBoost: Double
    /// App bundle identifiers bypassed entirely (e.g., VMs, remote desktops, games).
    public var excludedBundleIDs: Set<String>

    public static let `default` = ScrollSettings()

    public init(
        isEnabled: Bool = true,
        reverseVertical: Bool = true,
        reverseHorizontal: Bool = false,
        smoothScrolling: Bool = true,
        stepPixels: Double = 42,
        durationSeconds: Double = 0.26,
        speedBoost: Double = 1.35,
        excludedBundleIDs: Set<String> = []
    ) {
        self.isEnabled = isEnabled
        self.reverseVertical = reverseVertical
        self.reverseHorizontal = reverseHorizontal
        self.smoothScrolling = smoothScrolling
        self.stepPixels = stepPixels
        self.durationSeconds = durationSeconds
        self.speedBoost = speedBoost
        self.excludedBundleIDs = excludedBundleIDs
        normalize()
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self.default
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled,
            reverseVertical: try c.decodeIfPresent(Bool.self, forKey: .reverseVertical) ?? d.reverseVertical,
            reverseHorizontal: try c.decodeIfPresent(Bool.self, forKey: .reverseHorizontal) ?? d.reverseHorizontal,
            smoothScrolling: try c.decodeIfPresent(Bool.self, forKey: .smoothScrolling) ?? d.smoothScrolling,
            stepPixels: try c.decodeIfPresent(Double.self, forKey: .stepPixels) ?? d.stepPixels,
            durationSeconds: try c.decodeIfPresent(Double.self, forKey: .durationSeconds) ?? d.durationSeconds,
            speedBoost: try c.decodeIfPresent(Double.self, forKey: .speedBoost) ?? d.speedBoost,
            excludedBundleIDs: try c.decodeIfPresent(Set<String>.self, forKey: .excludedBundleIDs) ?? []
        )
    }

    public mutating func normalize() {
        stepPixels = stepPixels.isFinite ? min(max(stepPixels, 15), 100) : Self.default.stepPixels
        durationSeconds = durationSeconds.isFinite ? min(max(durationSeconds, 0.10), 0.60) : Self.default.durationSeconds
        speedBoost = speedBoost.isFinite ? min(max(speedBoost, 1), 2.5) : Self.default.speedBoost
    }
}
