import AppKit
import CoreGraphics
import DeskLiltSystem
import Foundation
import QuartzCore
@preconcurrency import ScreenCaptureKit

@MainActor
package final class WindowThumbnailService {
    private struct CachedEntry {
        let image: NSImage
        let capturedAt: Double
    }

    private static let maxCacheEntries = 20
    private static let warmMinInterval: Double = 8.0
    private static let maxPixelWidth: CGFloat = 440
    private static let maxPixelHeight: CGFloat = 280

    private var cache: [UInt32: CachedEntry] = [:]
    private var captureTask: Task<Void, Never>?
    private var activeBatchWindowIDs: Set<UInt32> = []

    package static var isSupported: Bool {
        if #available(macOS 14.0, *) { return true }
        return false
    }

    package static var hasPermission: Bool {
        isSupported && CGPreflightScreenCaptureAccess()
    }

    package static func requestPermissionAndOpenSettings() {
        guard isSupported else { return }
        _ = CGRequestScreenCaptureAccess()
        PermissionManager.openScreenCaptureSettings()
    }

    func cachedThumbnail(for cgWindowID: UInt32?) -> NSImage? {
        guard let wid = cgWindowID else { return nil }
        return cache[wid]?.image
    }

    func pruneCache(keeping validWindowIDs: Set<UInt32>) {
        cache = cache.filter { validWindowIDs.contains($0.key) }
    }

    func cancelActiveBatch() {
        guard !activeBatchWindowIDs.isEmpty else { return }
        captureTask?.cancel()
        activeBatchWindowIDs.removeAll()
    }

    func clearCache() {
        captureTask?.cancel()
        activeBatchWindowIDs.removeAll()
        cache.removeAll()
    }

    /// Quietly warms thumbnails for up to 2 frontmost active windows on an 8s cooldown
    /// to avoid waking ScreenCaptureKit on every casual app click.
    func warmCapture(windowIDs: [UInt32]) {
        guard activeBatchWindowIDs.isEmpty, Self.hasPermission, !windowIDs.isEmpty else { return }
        let now = CACurrentMediaTime()
        let staleIDs = windowIDs.prefix(2).filter { wid in
            guard let existing = cache[wid] else { return true }
            return (now - existing.capturedAt) >= Self.warmMinInterval
        }
        guard !staleIDs.isEmpty else { return }

        startBatch(windowIDs: Array(staleIDs), onReady: nil)
    }

    /// Concurrently captures fresh thumbnails for visible switcher cards.
    /// When `onlyMissingOrChanged` is true, avoids restarting an already-running batch that covers the same windows.
    func captureThumbnails(
        for windowIDs: [UInt32],
        onlyMissingOrChanged: Bool = false,
        onReady: @escaping @MainActor (UInt32, NSImage) -> Void
    ) {
        guard Self.hasPermission, !windowIDs.isEmpty else {
            cancelActiveBatch()
            return
        }

        let requestedSet = Set(windowIDs)
        if onlyMissingOrChanged, requestedSet.isSubset(of: activeBatchWindowIDs) {
            return
        }

        let targetIDs: [UInt32]
        if onlyMissingOrChanged {
            let now = CACurrentMediaTime()
            targetIDs = windowIDs.filter { wid in
                guard let entry = cache[wid] else { return true }
                return (now - entry.capturedAt) >= 1.5
            }
            guard !targetIDs.isEmpty else { return }
        } else {
            targetIDs = windowIDs
        }

        startBatch(windowIDs: targetIDs, onReady: onReady)
    }

    private func startBatch(
        windowIDs: [UInt32],
        onReady: (@MainActor (UInt32, NSImage) -> Void)?
    ) {
        // A cancelled ScreenCaptureKit request can still be in flight. Drain the
        // previous batch before starting another so warm and visible work share the limit.
        let previous = captureTask
        previous?.cancel()
        activeBatchWindowIDs = onReady == nil ? [] : Set(windowIDs)
        captureTask = Task { [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await self.performCapture(windowIDs: windowIDs, onReady: onReady)
            if !Task.isCancelled {
                self.captureTask = nil
                self.activeBatchWindowIDs.removeAll()
            }
        }
    }

    private func performCapture(
        windowIDs: [UInt32],
        onReady: (@MainActor (UInt32, NSImage) -> Void)?
    ) async {
        guard #available(macOS 14.0, *) else { return }
        guard !Task.isCancelled else { return }

        let shareableWindows: [SCWindow]
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(
                false,
                onScreenWindowsOnly: true
            )
            shareableWindows = content.windows
        } catch {
            return
        }

        guard !Task.isCancelled else { return }

        var byID: [UInt32: SCWindow] = [:]
        byID.reserveCapacity(shareableWindows.count)
        for window in shareableWindows {
            byID[window.windowID] = window
        }

        await Self.processBatch(windowIDs: windowIDs) { [byID] wid in
            guard let window = byID[wid],
                  let (cgImage, pointSize) = await Self.captureSingleWindow(scWindow: window),
                  !Task.isCancelled
            else {
                return
            }
            let image = NSImage(cgImage: cgImage, size: pointSize)
            self.storeInCache(wid: wid, image: image)
            onReady?(wid, image)
        }
    }

    static func processBatch(
        windowIDs: [UInt32],
        capture: @escaping @MainActor @Sendable (UInt32) async -> Void
    ) async {
        let maxConcurrentCaptures = 3
        await withTaskGroup(of: Void.self) { group in
            for (index, id) in windowIDs.enumerated() {
                if index >= maxConcurrentCaptures {
                    await group.next()
                }
                guard !Task.isCancelled else { break }
                group.addTask {
                    guard !Task.isCancelled else { return }
                    await capture(id)
                }
            }
        }
    }

    @available(macOS 14.0, *)
    private static func captureSingleWindow(scWindow: SCWindow) async -> (CGImage, NSSize)? {
        let frame = scWindow.frame
        guard frame.width >= 40, frame.height >= 30 else { return nil }

        let aspect = frame.width / frame.height
        let targetWidth: CGFloat
        let targetHeight: CGFloat
        if aspect >= (maxPixelWidth / maxPixelHeight) {
            targetWidth = maxPixelWidth
            targetHeight = max(60, (maxPixelWidth / aspect).rounded())
        } else {
            targetHeight = maxPixelHeight
            targetWidth = max(80, (maxPixelHeight * aspect).rounded())
        }

        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let config = SCStreamConfiguration()
        config.width = Int(targetWidth)
        config.height = Int(targetHeight)
        config.scalesToFit = true
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true

        do {
            let cgImage = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            let pointSize = NSSize(width: targetWidth / 2.0, height: targetHeight / 2.0)
            return (cgImage, pointSize)
        } catch {
            return nil
        }
    }

    private func storeInCache(wid: UInt32, image: NSImage) {
        let now = CACurrentMediaTime()
        cache[wid] = CachedEntry(image: image, capturedAt: now)
        if cache.count > Self.maxCacheEntries {
            let overflow = cache.count - Self.maxCacheEntries
            let oldestKeys = cache
                .sorted { $0.value.capturedAt < $1.value.capturedAt }
                .prefix(overflow)
                .map(\.key)
            for key in oldestKeys {
                cache.removeValue(forKey: key)
            }
        }
    }
}
