import ApplicationServices
import CoreGraphics

/// Wrapper so discovered AXUIElement handles can cross safely from background scan threads back to MainActor.
final class AXWindowHandle: @unchecked Sendable {
    let element: AXUIElement

    init(_ element: AXUIElement) {
        self.element = element
    }
}

struct DiscoveredWindow: Sendable {
    let item: SwitcherWindowItem
    let axHandle: AXWindowHandle?

    var axWindow: AXUIElement? {
        axHandle?.element
    }
}

struct AppScanInput: Sendable {
    let pid: Int32
    let bundleID: String?
    let appName: String
    let isHidden: Bool
}

struct QuartzWindowInfo: Sendable {
    let cgWindowID: UInt32
    let pid: Int32
    let zOrder: Int
    let bounds: CGRect
}

struct QuartzSnapshot: Sendable {
    let onScreenByID: [UInt32: QuartzWindowInfo]
    let onScreenByPID: [Int32: [QuartzWindowInfo]]
    let allByID: [UInt32: QuartzWindowInfo]
    let allByPID: [Int32: [QuartzWindowInfo]]
}
