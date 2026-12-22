import AppKit
import ApplicationServices

@MainActor
package enum PermissionManager {
    package static var isTrusted: Bool { AXIsProcessTrusted() }

    package static func requestAccessibility() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        openSettings("Privacy_Accessibility")
    }

    package static func openScreenCaptureSettings() {
        openSettings("Privacy_ScreenCapture")
    }

    private static func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
