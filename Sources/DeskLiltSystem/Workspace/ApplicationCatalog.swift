import AppKit

/// A main-actor facade over NSRunningApplication so feature modules do not need to
/// look up processes or manage workspace objects themselves.
@MainActor
package final class ApplicationHandle {
    private let application: NSRunningApplication

    init(_ application: NSRunningApplication) {
        self.application = application
    }

    package var processIdentifier: pid_t { application.processIdentifier }
    package var bundleIdentifier: String? { application.bundleIdentifier }
    package var localizedName: String? { application.localizedName }
    package var icon: NSImage? { application.icon }
    package var isHidden: Bool { application.isHidden }
    package var isTerminated: Bool { application.isTerminated }
    package var activationPolicy: NSApplication.ActivationPolicy { application.activationPolicy }

    @discardableResult
    package func unhide() -> Bool { application.unhide() }

    @discardableResult
    package func hide() -> Bool { application.hide() }

    @discardableResult
    package func terminate() -> Bool { application.terminate() }

    package func activate() {
        if #available(macOS 14, *) {
            application.activate(options: [])
        } else {
            application.activate(options: [.activateIgnoringOtherApps])
        }
    }
}

@MainActor
package enum ApplicationCatalog {
    package static var frontmostApplication: ApplicationHandle? {
        NSWorkspace.shared.frontmostApplication.map(ApplicationHandle.init)
    }

    package static var runningApplications: [ApplicationHandle] {
        NSWorkspace.shared.runningApplications.map(ApplicationHandle.init)
    }

    package static func application(pid: pid_t) -> ApplicationHandle? {
        NSRunningApplication(processIdentifier: pid).map(ApplicationHandle.init)
    }

    package static func bundleIdentifier(for pid: pid_t) -> String? {
        application(pid: pid)?.bundleIdentifier
    }

    package static func localizedName(for pid: pid_t) -> String? {
        application(pid: pid)?.localizedName
    }

    package static func icon(for pid: pid_t) -> NSImage? {
        application(pid: pid)?.icon
    }

    package static var defaultApplicationIcon: NSImage {
        NSWorkspace.shared.icon(for: .applicationBundle)
    }
}
