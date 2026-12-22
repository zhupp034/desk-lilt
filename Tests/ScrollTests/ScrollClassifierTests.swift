import Foundation
import Testing
import DeskLiltCore
@testable import Scroll

@Suite("ScrollClassifier")
struct ScrollClassifierTests {
    @Test("Passes through when globally disabled")
    func disabledPassesThrough() {
        var settings = ScrollSettings.default
        settings.isEnabled = false
        let event = ScrollEventSnapshot(deltaAxis1: 1)
        #expect(ScrollClassifier.classify(event: event, settings: settings) == .passThrough)
    }

    @Test("Passes through synthetic events to avoid infinite loop")
    func syntheticEventPassesThrough() {
        let event = ScrollEventSnapshot(
            userData: ScrollClassifier.syntheticEventTag,
            deltaAxis1: 2
        )
        #expect(ScrollClassifier.classify(event: event, settings: .default) == .passThrough)
    }

    @Test("Passes through excluded apps")
    func excludedAppPassesThrough() {
        var settings = ScrollSettings.default
        settings.excludedBundleIDs = ["com.example.vm"]
        let event = ScrollEventSnapshot(deltaAxis1: 1, frontmostBundleID: "com.example.vm")
        #expect(ScrollClassifier.classify(event: event, settings: settings) == .passThrough)
    }

    @Test("Leaves continuous trackpad and momentum events untouched")
    func continuousTrackpadPassesThrough() {
        let continuous = ScrollEventSnapshot(isContinuous: true, pointDeltaAxis1: 12)
        let phase = ScrollEventSnapshot(scrollPhase: 2, deltaAxis1: 1)
        let momentum = ScrollEventSnapshot(momentumPhase: 2, deltaAxis1: 1)

        #expect(ScrollClassifier.classify(event: continuous, settings: .default) == .passThrough)
        #expect(ScrollClassifier.classify(event: phase, settings: .default) == .passThrough)
        #expect(ScrollClassifier.classify(event: momentum, settings: .default) == .passThrough)
    }

    @Test("Passes through zoom modifier scroll events")
    func zoomModifierPassesThrough() {
        let event = ScrollEventSnapshot(deltaAxis1: 1, hasZoomModifier: true)
        #expect(ScrollClassifier.classify(event: event, settings: .default) == .passThrough)
    }

    @Test("Reverses in place when smooth scrolling is disabled")
    func reverseInPlaceWhenNotSmooth() {
        var settings = ScrollSettings.default
        settings.smoothScrolling = false
        settings.reverseVertical = true
        settings.reverseHorizontal = false

        let event = ScrollEventSnapshot(deltaAxis1: 1)
        #expect(
            ScrollClassifier.classify(event: event, settings: settings)
                == .reverseInPlace(flipVertical: true, flipHorizontal: false)
        )

        settings.reverseVertical = false
        #expect(ScrollClassifier.classify(event: event, settings: settings) == .passThrough)
    }

    @Test("Maps Shift + vertical wheel to horizontal scroll in smooth mode")
    func shiftVerticalMapsToHorizontalSmooth() {
        var settings = ScrollSettings.default
        settings.reverseVertical = true
        settings.reverseHorizontal = false

        let event = ScrollEventSnapshot(deltaAxis1: -2, hasShiftModifier: true)
        #expect(
            ScrollClassifier.classify(event: event, settings: settings)
                == .smoothConsume(deltaX: -2.0, deltaY: 0.0)
        )

        settings.reverseHorizontal = true
        #expect(
            ScrollClassifier.classify(event: event, settings: settings)
                == .smoothConsume(deltaX: 2.0, deltaY: 0.0)
        )
    }

    @Test("Respects reverseHorizontal for Shift + vertical wheel in non-smooth mode")
    func shiftVerticalInNonSmoothMode() {
        var settings = ScrollSettings.default
        settings.smoothScrolling = false
        settings.reverseVertical = true
        settings.reverseHorizontal = false

        let event = ScrollEventSnapshot(deltaAxis1: -1, hasShiftModifier: true)
        #expect(ScrollClassifier.classify(event: event, settings: settings) == .passThrough)

        settings.reverseHorizontal = true
        #expect(
            ScrollClassifier.classify(event: event, settings: settings)
                == .reverseInPlace(flipVertical: true, flipHorizontal: false)
        )
    }

    @Test("Consumes discrete wheel event and flips vertical sign in smooth mode")
    func smoothConsumeFlipsSigns() {
        var settings = ScrollSettings.default
        settings.reverseVertical = true
        settings.reverseHorizontal = false

        let event = ScrollEventSnapshot(
            deltaAxis1: -3,
            deltaAxis2: 2,
            fixedPtDeltaAxis1: -3.0,
            fixedPtDeltaAxis2: 2.0
        )
        #expect(
            ScrollClassifier.classify(event: event, settings: settings)
                == .smoothConsume(deltaX: 2.0, deltaY: 3.0)
        )
    }

    @Test("Prioritizes fixedPtDelta over integer delta and falls back cleanly")
    func fieldPriorityAndFallback() {
        var settings = ScrollSettings.default
        settings.reverseVertical = false

        let fixedPriority = ScrollEventSnapshot(
            deltaAxis1: 1,
            pointDeltaAxis1: 10,
            fixedPtDeltaAxis1: 0.25
        )
        #expect(
            ScrollClassifier.classify(event: fixedPriority, settings: settings)
                == .smoothConsume(deltaX: 0.0, deltaY: 0.25)
        )

        let pointEvent = ScrollEventSnapshot(pointDeltaAxis1: 20)
        #expect(
            ScrollClassifier.classify(event: pointEvent, settings: .default)
                == .smoothConsume(deltaX: 0.0, deltaY: -2.0)
        )

        let spikeEvent = ScrollEventSnapshot(deltaAxis1: 100)
        #expect(
            ScrollClassifier.classify(event: spikeEvent, settings: .default)
                == .smoothConsume(deltaX: 0.0, deltaY: -12.0)
        )

        let zeroEvent = ScrollEventSnapshot()
        #expect(ScrollClassifier.classify(event: zeroEvent, settings: .default) == .passThrough)
    }
}
