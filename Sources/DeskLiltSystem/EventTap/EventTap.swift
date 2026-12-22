import CoreGraphics
import Foundation

/// The manager owns both taps and invalidates them before releasing their callback contexts.
@MainActor
final class EventTap {
    private let mask: CGEventMask
    private let locations: [CGEventTapLocation]
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    var consume: (@MainActor (CGEventType, CGEvent) -> Bool)?
    var onDisabled: (() -> Void)?

    init(events: [CGEventType], locations: [CGEventTapLocation]) {
        mask = events.reduce(0) { $0 | (CGEventMask(1) << $1.rawValue) }
        self.locations = locations
    }

    var isActive: Bool {
        guard let port else { return false }
        return CFMachPortIsValid(port) && CGEvent.tapIsEnabled(tap: port)
    }

    func setEnabled(_ enabled: Bool) -> Bool {
        guard enabled else {
            stop()
            return false
        }
        if isActive { return true }
        if let port, CFMachPortIsValid(port) {
            CGEvent.tapEnable(tap: port, enable: true)
            if isActive { return true }
        }
        stop()
        for location in locations {
            guard let tap = CGEvent.tapCreate(
                tap: location, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
                callback: { _, type, event, context in
                    guard let context else { return Unmanaged.passUnretained(event) }
                    let owner = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
                    let consumed = MainActor.assumeIsolated {
                        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                            owner.onDisabled?()
                            return false
                        }
                        return owner.consume?(type, event) ?? false
                    }
                    return consumed ? nil : Unmanaged.passUnretained(event)
                },
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            ) else { continue }
            guard let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
                CFMachPortInvalidate(tap)
                continue
            }
            port = tap
            source = runLoopSource
            CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            if isActive { return true }
            stop()
        }
        return false
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        port = nil
        source = nil
    }
}
