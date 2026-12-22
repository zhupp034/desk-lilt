import CoreGraphics
import Foundation

extension WindowDiscovery {
    /// Returns the frontmost on-screen Quartz CGWindowID for a given PID (or overall frontmost if pid is nil).
    static func frontmostOnScreenWindowID(for pid: Int32? = nil) -> UInt32? {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        guard let windowList = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return nil
        }

        for info in windowList {
            guard let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue, layer == 0 else {
                continue
            }
            if let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue, alpha <= 0.01 {
                continue
            }
            guard let ownerPID = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  ownerPID != selfPID
            else {
                continue
            }
            if let pid, ownerPID != pid {
                continue
            }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width >= 60,
                  bounds.height >= 40
            else {
                continue
            }
            if let wid = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value {
                return wid
            }
        }
        return nil
    }

    static func collectQuartzSnapshot(excludingPID selfPID: pid_t) -> QuartzSnapshot {
        let onScreen = parseQuartzList(
            options: [.optionOnScreenOnly, .excludeDesktopElements],
            excludingPID: selfPID
        )
        let all = parseQuartzList(options: [.optionAll, .excludeDesktopElements], excludingPID: selfPID)
        return QuartzSnapshot(
            onScreenByID: onScreen.byID,
            onScreenByPID: onScreen.byPID,
            allByID: all.byID,
            allByPID: all.byPID
        )
    }

    private static func parseQuartzList(
        options: CGWindowListOption,
        excludingPID selfPID: pid_t
    ) -> (byID: [UInt32: QuartzWindowInfo], byPID: [Int32: [QuartzWindowInfo]]) {
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return ([:], [:])
        }

        var byID: [UInt32: QuartzWindowInfo] = [:]
        var byPID: [Int32: [QuartzWindowInfo]] = [:]
        var zOrder = 0

        for info in windowList {
            guard let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue, layer == 0 else {
                continue
            }
            if let alpha = (info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue, alpha <= 0.01 {
                continue
            }
            guard let ownerPID = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
                  ownerPID != selfPID
            else {
                continue
            }
            guard let windowNumber = (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value else {
                continue
            }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  bounds.width >= 60,
                  bounds.height >= 40
            else {
                continue
            }

            let entry = QuartzWindowInfo(
                cgWindowID: windowNumber,
                pid: ownerPID,
                zOrder: zOrder,
                bounds: bounds
            )
            zOrder += 1
            byID[windowNumber] = entry
            byPID[ownerPID, default: []].append(entry)
        }

        return (byID, byPID)
    }
}
