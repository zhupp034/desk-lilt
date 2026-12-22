import Foundation
import Testing
@testable import MacScrollHelperCore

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

    @Test("Reversing direction immediately discards opposite remaining travel")
    func directionReversalCancelsDebt() {
        var engine = SmoothScrollEngine()
        let settings = ScrollSettings.default

        engine.enqueue(deltaX: 0, deltaY: 3.0, timestamp: 1.0, settings: settings)
        #expect(engine.remainingY > 0)

        engine.enqueue(deltaX: 0, deltaY: -1.0, timestamp: 1.05, settings: settings)
        #expect(engine.remainingY < 0)
        #expect(abs(engine.remainingY - (-settings.stepPixels)) < 0.001)
    }

    @Test("Rapid same-direction impulses apply speed boost")
    func rapidStreakAppliesBoost() {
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
