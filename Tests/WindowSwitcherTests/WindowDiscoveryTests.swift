import CoreGraphics
import Testing
@testable import WindowSwitcher

@Suite("WindowDiscovery")
struct WindowDiscoveryTests {
    private let app = AppScanInput(pid: 42, bundleID: nil, appName: "Example", isHidden: false)
    private let bounds = CGRect(x: 50, y: 120, width: 900, height: 600)

    private func snapshot(visible: [UInt32], offSpace: [UInt32] = [], pid: Int32 = 42) -> QuartzSnapshot {
        let windows = (visible + offSpace).enumerated().map { offset, id in
            QuartzWindowInfo(cgWindowID: id, pid: pid, zOrder: offset, bounds: bounds)
        }
        let onScreen = Array(windows.prefix(visible.count))
        return QuartzSnapshot(
            onScreenByID: Dictionary(uniqueKeysWithValues: onScreen.map { ($0.cgWindowID, $0) }),
            onScreenByPID: Dictionary(grouping: onScreen, by: \.pid),
            allByID: Dictionary(uniqueKeysWithValues: windows.map { ($0.cgWindowID, $0) }),
            allByPID: Dictionary(grouping: windows, by: \.pid)
        )
    }

    private func window(_ id: UInt32?, fullscreen: Bool = false) -> AXWindowReader.BatchAXAttributes {
        AXWindowReader.BatchAXAttributes(
            cgWindowID: id,
            position: bounds.origin,
            size: bounds.size,
            isFullscreen: fullscreen
        )
    }

    @Test("AX identity overrides geometry and duplicate Quartz IDs are emitted once")
    func exactWindowIdentity() {
        let items = WindowDiscovery.matchWindows(
            app: app,
            quartz: snapshot(visible: [200]),
            includeMinimized: false,
            windows: [window(100), window(nil), window(200), window(200)]
        )
        #expect(items.map(\.id) == [SwitcherWindowID(pid: 42, cgWindowID: 200, axIndex: 2)])
    }

    @Test("A geometry fallback needs one unambiguous AX and Quartz window")
    func ambiguousBounds() {
        func match(_ candidates: [UInt32], _ count: Int) -> [SwitcherWindowItem] {
            WindowDiscovery.matchWindows(
                app: app,
                quartz: snapshot(visible: candidates),
                includeMinimized: false,
                windows: Array(repeating: window(nil), count: count)
            )
        }
        #expect(match([200], 1).first?.id.cgWindowID == 200)
        #expect(match([200, 201], 1).isEmpty)
        #expect(match([200], 2).isEmpty)
        var offset = window(nil)
        offset.position = CGPoint(x: bounds.minX + 1, y: bounds.minY)
        let disputed = WindowDiscovery.matchWindows(
            app: app,
            quartz: snapshot(visible: [200]),
            includeMinimized: false,
            windows: [window(nil), offset]
        )
        #expect(disputed.isEmpty)
    }

    @Test("Active-only scan and cache preserve fullscreen windows on other Spaces")
    func fullscreenRefresh() throws {
        let quartz = snapshot(visible: [], offSpace: [100, 200])
        let items = WindowDiscovery.matchWindows(
            app: app,
            quartz: quartz,
            includeMinimized: false,
            windows: [window(100), window(200, fullscreen: true)]
        )
        let item = try #require(items.first)
        #expect(items.count == 1)
        #expect(item.id.cgWindowID == 200)
        #expect(!item.isOnCurrentSpace)
        #expect(WindowDiscovery.refreshedItem(item, quartz: quartz, isHidden: false, includeMinimized: false) == item)
        #expect(WindowDiscovery.refreshedItem(item, quartz: quartz, isHidden: true, includeMinimized: false) == nil)
        let gone = snapshot(visible: [])
        #expect(WindowDiscovery.refreshedItem(item, quartz: gone, isHidden: false, includeMinimized: false) == nil)
        let reused = snapshot(visible: [200], pid: 43)
        #expect(WindowDiscovery.refreshedItem(item, quartz: reused, isHidden: false, includeMinimized: false) == nil)
    }

    @Test("Missing private symbols and failed focus events signal the AppKit fallback")
    func activationFailure() {
        func activate(_ postEvent: DynamicBridges.SLPSPostEventRecordToFn?) -> Bool {
            DynamicBridges.activateViaSkyLightIfAvailable(
                pid: 42, cgWindowID: 200,
                getPSN: { _, _ in 0 },
                setFront: { _, _, _ in .success },
                postEvent: postEvent
            )
        }
        #expect(!activate(nil))
        #expect(!activate { _, event in event[8] == 1 ? .failure : .success })
        #expect(!activate { _, event in event[8] == 2 ? .failure : .success })
        #expect(activate { _, _ in .success })
    }

    @Test("Background scan cancellation is thread-safe and prevents publishing partial results")
    func cancellationToken() async {
        let cancellation = ScanCancellation()
        #expect(!cancellation.isCancelled)
        await withTaskGroup(of: Void.self) { group in
            group.addTask { cancellation.cancel() }
            group.addTask { _ = cancellation.isCancelled }
        }
        #expect(cancellation.isCancelled)
    }
}
