import CoreGraphics
import DeskLiltCore
import Foundation
import OSLog

package struct TapStatus: Equatable, Sendable {
    package let isTrusted: Bool
    package let isScrollActive: Bool
    package let isKeyboardActive: Bool

    package init(isTrusted: Bool = false, isScrollActive: Bool = false, isKeyboardActive: Bool = false) {
        self.isTrusted = isTrusted
        self.isScrollActive = isScrollActive
        self.isKeyboardActive = isKeyboardActive
    }

    package func hasLostActiveTap(isScrollTapActive: Bool, isKeyboardTapActive: Bool) -> Bool {
        (isScrollActive && !isScrollTapActive) || (isKeyboardActive && !isKeyboardTapActive)
    }
}

package struct TapRequirements: Equatable, Sendable {
    let scroll: Bool
    let keyboard: Bool

    package init(_ settings: AppSettings) {
        scroll = settings.scroll.isEnabled
        keyboard = settings.windowSwitcher.isEnabled
    }

    package func needsRetry(_ status: TapStatus) -> Bool {
        (scroll && (!status.isTrusted || !status.isScrollActive))
            || (keyboard && (!status.isTrusted || !status.isKeyboardActive))
    }
}

@MainActor
package final class EventTapManager {
    private let scrollTap = EventTap(events: [.scrollWheel], locations: [.cghidEventTap])
    private let keyboardTap = EventTap(events: [.keyDown, .flagsChanged], locations: [.cgSessionEventTap, .cghidEventTap])
    private var retryTimer: Timer?
    private var requirements: TapRequirements?
    private let logger = Logger(subsystem: DeskLiltIdentity.bundleID, category: "EventTap")

    package private(set) var status = TapStatus()
    package var onStatusChange: ((TapStatus) -> Void)?
    package var onInterruption: (() -> Void)?

    package init(
        scroll: @escaping @MainActor (CGEvent) -> Bool,
        keyboard: @escaping @MainActor (CGEventType, CGEvent) -> Bool
    ) {
        scrollTap.consume = { _, event in scroll(event) }
        keyboardTap.consume = keyboard
        for tap in [scrollTap, keyboardTap] {
            tap.onDisabled = { [weak self] in self?.refresh() }
        }
    }

    package func configure(_ required: TapRequirements) {
        guard requirements != required else { return }
        requirements = required
        refresh()
    }

    package func refresh() {
        guard let requirements else { return }
        let trusted = PermissionManager.isTrusted
        let lostActiveTap = status.hasLostActiveTap(
            isScrollTapActive: scrollTap.isActive,
            isKeyboardTapActive: keyboardTap.isActive
        )
        if (status.isTrusted && !trusted) || lostActiveTap {
            onInterruption?()
        }
        let next = TapStatus(
            isTrusted: trusted,
            isScrollActive: scrollTap.setEnabled(trusted && requirements.scroll),
            isKeyboardActive: keyboardTap.setEnabled(trusted && requirements.keyboard)
        )
        if requirements.needsRetry(next) {
            if retryTimer == nil {
                retryTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.refresh() }
                }
            }
        } else {
            retryTimer?.invalidate()
            retryTimer = nil
        }
        guard status != next else { return }
        status = next
        logger.info("Trusted=\(next.isTrusted) scroll=\(next.isScrollActive) keyboard=\(next.isKeyboardActive)")
        onStatusChange?(next)
    }

    package func stop() {
        requirements = nil
        retryTimer?.invalidate()
        retryTimer = nil
        scrollTap.stop()
        keyboardTap.stop()
        status = TapStatus()
    }
}
