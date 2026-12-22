import Foundation

struct SwitcherWindowID: Hashable, Sendable {
    let pid: Int32
    /// On-screen Quartz window ID when correlated, or nil for minimized/hidden AX-only windows.
    let cgWindowID: UInt32?
    /// Fallback index within the application's AX window list.
    let axIndex: Int

    init(pid: Int32, cgWindowID: UInt32? = nil, axIndex: Int = 0) {
        self.pid = pid
        self.cgWindowID = cgWindowID
        self.axIndex = axIndex
    }
}

struct SwitcherWindowItem: Equatable, Sendable {
    let id: SwitcherWindowID
    let pid: Int32
    let bundleID: String?
    let appName: String
    let title: String
    let isMinimized: Bool
    let isHidden: Bool
    let isFullscreen: Bool
    let isOnCurrentSpace: Bool
    let zOrder: Int

    init(
        id: SwitcherWindowID,
        pid: Int32,
        bundleID: String?,
        appName: String,
        title: String,
        isMinimized: Bool = false,
        isHidden: Bool = false,
        isFullscreen: Bool = false,
        isOnCurrentSpace: Bool = true,
        zOrder: Int = Int.max
    ) {
        self.id = id
        self.pid = pid
        self.bundleID = bundleID
        self.appName = appName
        self.title = title
        self.isMinimized = isMinimized
        self.isHidden = isHidden
        self.isFullscreen = isFullscreen
        self.isOnCurrentSpace = isOnCurrentSpace
        self.zOrder = zOrder
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? appName : trimmed
    }

    func matchesIdentity(of other: SwitcherWindowItem) -> Bool {
        if let lhsCG = id.cgWindowID, let rhsCG = other.id.cgWindowID {
            return pid == other.pid && lhsCG == rhsCG
        }
        return pid == other.pid && id.axIndex == other.id.axIndex && title == other.title
    }
}

enum SwitcherMode: Equatable, Sendable {
    case allWindows
    case sameApp(pid: Int32)
}
