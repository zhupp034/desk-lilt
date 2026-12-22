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

    public static let `default` = ScrollSettings(
        isEnabled: true,
        reverseVertical: true,
        reverseHorizontal: false,
        smoothScrolling: true,
        stepPixels: 42.0,
        durationSeconds: 0.26,
        speedBoost: 1.35,
        excludedBundleIDs: []
    )

    public init(
        isEnabled: Bool,
        reverseVertical: Bool,
        reverseHorizontal: Bool,
        smoothScrolling: Bool,
        stepPixels: Double,
        durationSeconds: Double,
        speedBoost: Double,
        excludedBundleIDs: Set<String>
    ) {
        self.isEnabled = isEnabled
        self.reverseVertical = reverseVertical
        self.reverseHorizontal = reverseHorizontal
        self.smoothScrolling = smoothScrolling
        self.stepPixels = Self.clamp(stepPixels, min: 15.0, max: 100.0)
        self.durationSeconds = Self.clamp(durationSeconds, min: 0.10, max: 0.60)
        self.speedBoost = Self.clamp(speedBoost, min: 1.0, max: 2.5)
        self.excludedBundleIDs = excludedBundleIDs
    }

    public mutating func normalize() {
        stepPixels = Self.clamp(stepPixels, min: 15.0, max: 100.0)
        durationSeconds = Self.clamp(durationSeconds, min: 0.10, max: 0.60)
        speedBoost = Self.clamp(speedBoost, min: 1.0, max: 2.5)
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.min(Swift.max(value, lower), upper)
    }
}
