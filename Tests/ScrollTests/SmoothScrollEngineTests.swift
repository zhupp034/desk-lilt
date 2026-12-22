import Foundation
import Testing
import DeskLiltCore
@testable import Scroll

@Suite("SmoothScrollEngine")
struct SmoothScrollEngineTests {
    @Test("Single notch settles accurately to configured step pixels and goes idle")
    func settlesToExpectedTotal() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 48.0
        settings.durationSeconds = 0.25

        engine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 1.0, settings: settings)
        #expect(engine.isActive)

        var totalY: Int64 = 0
        for _ in 0..<120 {
            if let frame = engine.step(dt: 1.0 / 120.0, durationSeconds: settings.durationSeconds) {
                totalY += frame.dy
            }
            if !engine.isActive {
                break
            }
        }

        #expect(!engine.isActive)
        #expect(totalY == 48)
    }

    @Test("Simultaneous X and Y impulses settle accurately on both axes")
    func settlesDualAxisAccurately() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 30.0
        settings.durationSeconds = 0.20

        engine.enqueue(deltaX: -1.0, deltaY: 2.0, timestamp: 1.0, settings: settings)

        var totalX: Int64 = 0
        var totalY: Int64 = 0
        for _ in 0..<150 {
            if let frame = engine.step(dt: 1.0 / 120.0, durationSeconds: settings.durationSeconds) {
                totalX += frame.dx
                totalY += frame.dy
            }
            if !engine.isActive {
                break
            }
        }

        #expect(!engine.isActive)
        #expect(totalX == -30)
        #expect(totalY == 60)
    }

    @Test("Sub-pixel hi-res micro-ticks accumulate without being swallowed")
    func preservesSubPixelMicroTicks() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 20.0
        settings.speedBoost = 1.0

        // Each micro-tick is 0.0125 * 20 = 0.25 px; 4 ticks must total exactly 1 px.
        var totalY: Int64 = 0
        for i in 0..<4 {
            engine.enqueue(deltaX: 0, deltaY: 0.0125, timestamp: Double(i) * 0.2, settings: settings)
            for _ in 0..<20 {
                if let frame = engine.step(dt: 1.0 / 120.0, durationSeconds: settings.durationSeconds) {
                    totalY += frame.dy
                }
                if !engine.isActive {
                    break
                }
            }
        }

        #expect(!engine.isActive)
        #expect(totalY == 1)
    }

    @Test("Reversing direction immediately discards opposite remaining travel and carry")
    func directionReversalCancelsDebt() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 40.0

        // Leave positive sub-pixel carry in idle state, then reverse.
        engine.enqueue(deltaX: 0, deltaY: 0.0125, timestamp: 0.5, settings: settings)
        _ = engine.step(dt: 1.0 / 60.0, durationSeconds: settings.durationSeconds)

        engine.enqueue(deltaX: 0, deltaY: 3.0, timestamp: 1.0, settings: settings)
        #expect(engine.remainingY > 0)

        engine.enqueue(deltaX: 0, deltaY: -1.0, timestamp: 1.05, settings: settings)
        #expect(engine.remainingY < 0)
        #expect(abs(engine.remainingY - (-settings.stepPixels)) < 0.001)
    }

    @Test("Rapid same-direction impulses apply speed boost and reset after pause")
    func rapidStreakAppliesBoostAndResets() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 40.0
        settings.speedBoost = 1.6

        engine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 10.00, settings: settings)
        let afterFirst = engine.remainingY
        #expect(abs(afterFirst - 40.0) < 0.001)

        engine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 10.04, settings: settings)
        let secondDelta = engine.remainingY - afterFirst
        #expect(secondDelta > 40.0)

        // Pause longer than 0.12s resets streak back to 1.0x.
        let beforeThird = engine.remainingY
        engine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 10.30, settings: settings)
        let thirdDelta = engine.remainingY - beforeThird
        #expect(abs(thirdDelta - 40.0) < 0.001)
    }

    @Test("Already HID-accelerated impulses dampen extra speed boost")
    func dampensBoostOnLargeHidSpikes() {
        var normalEngine = SmoothScrollEngine()
        var spikeEngine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 40.0
        settings.speedBoost = 2.0

        normalEngine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 1.00, settings: settings)
        normalEngine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 1.03, settings: settings)
        let normalMultiplier = (normalEngine.remainingY - 40.0) / 40.0

        spikeEngine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 1.00, settings: settings)
        spikeEngine.enqueue(deltaX: 0, deltaY: 6.0, timestamp: 1.03, settings: settings)
        let spikeMultiplier = (spikeEngine.remainingY - 40.0) / (6.0 * 40.0)

        #expect(spikeMultiplier < normalMultiplier)
    }

    @Test("Clamps runaway remaining travel during frantic spinning")
    func clampsMaxRemainingQueue() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 50.0
        let maxExpected = max(settings.stepPixels * 16.0, 900.0)

        for i in 0..<25 {
            engine.enqueue(deltaX: 0, deltaY: 5.0, timestamp: Double(i) * 0.01, settings: settings)
        }

        #expect(engine.remainingY <= maxExpected + 0.001)
    }

    @Test("Clamps huge dt spikes cleanly")
    func clampsHugeDt() {
        var engine = SmoothScrollEngine()
        var settings = ScrollSettings.default
        settings.stepPixels = 50.0

        engine.enqueue(deltaX: 0, deltaY: 1.0, timestamp: 0, settings: settings)
        let frame = engine.step(dt: 10.0, durationSeconds: 0.30)
        #expect(frame != nil)
        #expect((frame?.dy ?? 0) > 0)
        #expect((frame?.dy ?? 0) < 50)
    }

    @Test("Settings clamp out-of-range values")
    func settingsClampValues() {
        let settings = ScrollSettings(
            isEnabled: true,
            reverseVertical: true,
            reverseHorizontal: false,
            smoothScrolling: true,
            stepPixels: 999,
            durationSeconds: 0.01,
            speedBoost: 99,
            excludedBundleIDs: []
        )
        #expect(settings.stepPixels == 100.0)
        #expect(settings.durationSeconds == 0.10)
        #expect(settings.speedBoost == 2.5)
    }

    @Test("Reset clears pending scroll state")
    func resetClearsState() {
        var engine = SmoothScrollEngine()
        engine.enqueue(deltaX: 1, deltaY: 2, timestamp: 0, settings: .default)
        #expect(engine.isActive)
        engine.reset()
        #expect(!engine.isActive)
        #expect(engine.remainingX == 0)
        #expect(engine.remainingY == 0)
    }
}
