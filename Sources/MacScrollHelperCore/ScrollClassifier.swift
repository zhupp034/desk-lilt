import Foundation

public struct ScrollEventSnapshot: Equatable, Sendable {
    public var userData: Int64
    public var isContinuous: Bool
    public var scrollPhase: Int64
    public var momentumPhase: Int64
    public var deltaAxis1: Int64
    public var deltaAxis2: Int64
    public var pointDeltaAxis1: Double
    public var pointDeltaAxis2: Double
    public var fixedPtDeltaAxis1: Double
    public var fixedPtDeltaAxis2: Double
    public var hasZoomModifier: Bool
    public var frontmostBundleID: String?

    public init(
        userData: Int64 = 0,
        isContinuous: Bool = false,
        scrollPhase: Int64 = 0,
        momentumPhase: Int64 = 0,
        deltaAxis1: Int64 = 0,
        deltaAxis2: Int64 = 0,
        pointDeltaAxis1: Double = 0,
        pointDeltaAxis2: Double = 0,
        fixedPtDeltaAxis1: Double = 0,
        fixedPtDeltaAxis2: Double = 0,
        hasZoomModifier: Bool = false,
        frontmostBundleID: String? = nil
    ) {
        self.userData = userData
        self.isContinuous = isContinuous
        self.scrollPhase = scrollPhase
        self.momentumPhase = momentumPhase
        self.deltaAxis1 = deltaAxis1
        self.deltaAxis2 = deltaAxis2
        self.pointDeltaAxis1 = pointDeltaAxis1
        self.pointDeltaAxis2 = pointDeltaAxis2
        self.fixedPtDeltaAxis1 = fixedPtDeltaAxis1
        self.fixedPtDeltaAxis2 = fixedPtDeltaAxis2
        self.hasZoomModifier = hasZoomModifier
        self.frontmostBundleID = frontmostBundleID
    }
}

public enum ScrollAction: Equatable, Sendable {
    case passThrough
    case reverseInPlace(flipVertical: Bool, flipHorizontal: Bool)
    case smoothConsume(deltaX: Double, deltaY: Double)
}

public enum ScrollClassifier {
    /// Custom tag placed in `eventSourceUserData` on every synthetic CGEvent we emit.
    public static let syntheticEventTag: Int64 = 0x4D53_484C_5052_0001

    public static func classify(
        event: ScrollEventSnapshot,
        settings: ScrollSettings
    ) -> ScrollAction {
        guard settings.isEnabled else {
            return .passThrough
        }

        // Never re-process events synthesized by this helper.
        if event.userData == syntheticEventTag {
            return .passThrough
        }

        // Respect per-app bypass list.
        if let bundleID = event.frontmostBundleID, settings.excludedBundleIDs.contains(bundleID) {
            return .passThrough
        }

        // Leave trackpad / Magic Mouse continuous and momentum gestures completely native.
        if event.isContinuous || event.scrollPhase != 0 || event.momentumPhase != 0 {
            return .passThrough
        }

        // Avoid breaking Cmd/Ctrl zoom gestures in browsers, editors, design apps, etc.
        if event.hasZoomModifier {
            return .passThrough
        }

        let flipV = settings.reverseVertical
        let flipH = settings.reverseHorizontal

        if !settings.smoothScrolling {
            if !flipV && !flipH {
                return .passThrough
            }
            return .reverseInPlace(flipVertical: flipV, flipHorizontal: flipH)
        }

        let rawY = extractNotchUnits(
            intDelta: event.deltaAxis1,
            fixedPtDelta: event.fixedPtDeltaAxis1,
            pointDelta: event.pointDeltaAxis1
        )
        let rawX = extractNotchUnits(
            intDelta: event.deltaAxis2,
            fixedPtDelta: event.fixedPtDeltaAxis2,
            pointDelta: event.pointDeltaAxis2
        )

        if rawX == 0 && rawY == 0 {
            return .passThrough
        }

        let signY = flipV ? -1.0 : 1.0
        let signX = flipH ? -1.0 : 1.0
        return .smoothConsume(deltaX: rawX * signX, deltaY: rawY * signY)
    }

    /// Converts macOS discrete wheel fields into a normalized notch-unit magnitude.
    static func extractNotchUnits(
        intDelta: Int64,
        fixedPtDelta: Double,
        pointDelta: Double
    ) -> Double {
        let base: Double
        if abs(fixedPtDelta) > 0.0001 {
            base = fixedPtDelta
        } else if intDelta != 0 {
            base = Double(intDelta)
        } else if abs(pointDelta) > 0.0001 {
            base = pointDelta / 10.0
        } else {
            return 0
        }
        // Clamp extreme spikes from faulty HID firmware or synthetic bursts.
        return min(max(base, -12.0), 12.0)
    }
}
