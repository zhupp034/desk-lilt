import DeskLiltCore
import Testing
@testable import DeskLiltSystem

@Suite("Independent event taps")
struct EventTapManagerTests {
    @Test("Only enabled features require access or retry", arguments: [false, true], [false, true])
    func retryPolicy(scroll: Bool, keyboard: Bool) {
        var settings = AppSettings.default
        settings.scroll.isEnabled = scroll
        settings.windowSwitcher.isEnabled = keyboard
        let taps = TapRequirements(settings)
        #expect(taps.needsRetry(TapStatus()) == (scroll || keyboard))
        #expect(taps.needsRetry(TapStatus(isTrusted: true, isScrollActive: true)) == keyboard)
        #expect(taps.needsRetry(TapStatus(isTrusted: true, isKeyboardActive: true)) == scroll)
        #expect(!taps.needsRetry(TapStatus(isTrusted: true, isScrollActive: scroll, isKeyboardActive: keyboard)))
    }

    @Test("Interruption resets either lost listener without treating disabled features as failures")
    func lostListener() {
        let status = TapStatus(isTrusted: true, isScrollActive: true, isKeyboardActive: true)
        #expect(!status.hasLostActiveTap(isScrollTapActive: true, isKeyboardTapActive: true))
        #expect(status.hasLostActiveTap(isScrollTapActive: false, isKeyboardTapActive: true))
        #expect(status.hasLostActiveTap(isScrollTapActive: true, isKeyboardTapActive: false))
        let scrollOnly = TapStatus(isTrusted: true, isScrollActive: true, isKeyboardActive: false)
        #expect(!scrollOnly.hasLostActiveTap(isScrollTapActive: true, isKeyboardTapActive: false))
    }
}
