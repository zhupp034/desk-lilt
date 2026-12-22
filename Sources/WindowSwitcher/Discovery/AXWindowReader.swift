import ApplicationServices
import CoreGraphics
import Foundation

enum AXWindowReader {
    private static let axFullScreenAttribute = "AXFullScreen"
    private static let batchAttributes: [String] = [
        kAXRoleAttribute,
        kAXSubroleAttribute,
        kAXMinimizedAttribute,
        kAXTitleAttribute,
        kAXPositionAttribute,
        kAXSizeAttribute,
        axFullScreenAttribute,
    ]

    struct BatchAXAttributes {
        var cgWindowID: UInt32?
        var bounds: CGRect? {
            guard let position, let size else { return nil }
            return CGRect(origin: position, size: size)
        }
        var role: String?
        var subrole: String?
        var isMinimized: Bool = false
        var title: String = ""
        var position: CGPoint?
        var size: CGSize?
        var isFullscreen: Bool = false
    }

    static func copyBatchAttributes(from element: AXUIElement) -> BatchAXAttributes? {
        var result = BatchAXAttributes()
        var valuesRef: CFArray?
        let err = AXUIElementCopyMultipleAttributeValues(
            element,
            batchAttributes as CFArray,
            AXCopyMultipleAttributeOptions(rawValue: 0),
            &valuesRef
        )

        guard err != .cannotComplete else { return nil }
        guard err == .success, let rawArray = valuesRef as? [AnyObject], rawArray.count == batchAttributes.count else {
            // Fallback to individual attribute reads if batch API fails for a particular app.
            result.role = copyStringAttribute(element, kAXRoleAttribute)
            result.subrole = copyStringAttribute(element, kAXSubroleAttribute)
            result.isMinimized = copyBoolAttribute(element, kAXMinimizedAttribute) ?? false
            result.title = copyStringAttribute(element, kAXTitleAttribute) ?? ""
            result.position = copyPointAttribute(element, kAXPositionAttribute)
            result.size = copySizeAttribute(element, kAXSizeAttribute)
            result.isFullscreen = copyBoolAttribute(element, axFullScreenAttribute) ?? false
            return result
        }

        result.role = rawArray[0] as? String
        result.subrole = rawArray[1] as? String
        result.isMinimized = (rawArray[2] as? NSNumber)?.boolValue ?? false
        result.title = (rawArray[3] as? String) ?? ""
        result.position = extractPoint(from: rawArray[4])
        result.size = extractSize(from: rawArray[5])
        result.isFullscreen = (rawArray[6] as? NSNumber)?.boolValue ?? false
        return result
    }

    static func copyAXWindows(from appElement: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)
        guard err == .success, let array = value as? [AXUIElement] else {
            return []
        }
        return array
    }

    private static func copyStringAttribute(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard err == .success else { return nil }
        return value as? String
    }

    static func copyBoolAttribute(_ element: AXUIElement, _ attribute: String) -> Bool? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard err == .success else { return nil }
        return (value as? NSNumber)?.boolValue
    }

    private static func copyPointAttribute(_ element: AXUIElement, _ attribute: String) -> CGPoint? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard err == .success, let value else { return nil }
        return extractPoint(from: value)
    }

    private static func copySizeAttribute(_ element: AXUIElement, _ attribute: String) -> CGSize? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        guard err == .success, let value else { return nil }
        return extractSize(from: value)
    }

    private static func extractPoint(from value: CFTypeRef) -> CGPoint? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = unsafeDowncast(value, to: AXValue.self)
        guard AXValueGetType(axValue) == .cgPoint else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(axValue, .cgPoint, &point) ? point : nil
    }

    private static func extractSize(from value: CFTypeRef) -> CGSize? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let axValue = unsafeDowncast(value, to: AXValue.self)
        guard AXValueGetType(axValue) == .cgSize else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(axValue, .cgSize, &size) ? size : nil
    }
}
