import AppKit
import ApplicationServices
import CoreGraphics
import DeskLiltSystem

@MainActor
enum WindowActions {
    static func activate(_ target: DiscoveredWindow) {
        let pid = target.item.pid
        guard let app = ApplicationCatalog.application(pid: pid), !app.isTerminated else {
            return
        }

        let wasHidden = app.isHidden
        if wasHidden {
            app.unhide()
        }

        var wasMinimized = target.item.isMinimized
        if let axWindow = target.axWindow {
            AXUIElementSetMessagingTimeout(axWindow, 0.25)
            if wasMinimized || (AXWindowReader.copyBoolAttribute(axWindow, kAXMinimizedAttribute) ?? false) {
                wasMinimized = true
                AXUIElementSetAttributeValue(axWindow, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
        }

        let bridges = DynamicBridges.shared
        let usedSkyLight = DynamicBridges.activateViaSkyLightIfAvailable(
            pid: pid,
            cgWindowID: target.item.id.cgWindowID,
            getPSN: bridges.getProcessForPID,
            setFront: bridges.slpsSetFrontProcessWithOptions,
            postEvent: bridges.slpsPostEventRecordTo
        )
        if let axWindow = target.axWindow {
            AXUIElementSetAttributeValue(axWindow, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
        }
        if !usedSkyLight || wasMinimized || wasHidden {
            app.activate()
            if let axWindow = target.axWindow {
                AXUIElementPerformAction(axWindow, kAXRaiseAction as CFString)
            }
        }
    }

    private static func verifiedActionWindow(_ target: DiscoveredWindow) -> AXUIElement? {
        guard let window = target.axWindow else { return nil }
        AXUIElementSetMessagingTimeout(window, 0.2)
        if let expected = target.item.id.cgWindowID,
           DynamicBridges.shared.axUIElementGetWindow != nil,
           DynamicBridges.resolveCGWindowID(for: window) != expected {
            return nil
        }
        return window
    }

    @discardableResult
    static func close(_ target: DiscoveredWindow) -> Bool {
        guard let axWindow = verifiedActionWindow(target) else { return false }
        var closeButtonRef: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(axWindow, kAXCloseButtonAttribute as CFString, &closeButtonRef)
        guard err == .success, let closeButtonRef else {
            return false
        }
        guard CFGetTypeID(closeButtonRef) == AXUIElementGetTypeID() else {
            return false
        }
        let closeButton = unsafeDowncast(closeButtonRef, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(closeButton, 0.2)
        return AXUIElementPerformAction(closeButton, kAXPressAction as CFString) == .success
    }

    static func toggleMinimize(_ target: DiscoveredWindow) -> Bool? {
        guard let axWindow = verifiedActionWindow(target) else { return nil }
        let currentlyMinimized = AXWindowReader.copyBoolAttribute(axWindow, kAXMinimizedAttribute) ?? target.item.isMinimized
        let nextValue = !currentlyMinimized
        let result = AXUIElementSetAttributeValue(
            axWindow,
            kAXMinimizedAttribute as CFString,
            nextValue ? kCFBooleanTrue : kCFBooleanFalse
        )
        return result == .success ? nextValue : nil
    }

    @discardableResult
    static func hideApp(pid: Int32) -> Bool {
        guard let app = ApplicationCatalog.application(pid: pid), !app.isTerminated else {
            return false
        }
        return app.hide()
    }

    @discardableResult
    static func quitApp(pid: Int32) -> Bool {
        guard let app = ApplicationCatalog.application(pid: pid), !app.isTerminated else {
            return false
        }
        return app.terminate()
    }
}
