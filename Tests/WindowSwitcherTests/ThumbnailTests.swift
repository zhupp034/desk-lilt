import CoreGraphics
import Testing
@testable import WindowSwitcher

@MainActor
@Suite("Window thumbnails")
struct ThumbnailTests {
    @Test("Selected and visible cards take priority, skipping duplicate or missing IDs")
    func prioritizesVisibleCards() {
        let top = CGRect(x: 0, y: 0, width: 40, height: 40)
        let middle = top.offsetBy(dx: 0, dy: 50)
        let bottom = top.offsetBy(dx: 0, dy: 100)
        let order = WindowSwitcherPanel.captureOrder(
            cards: [(1, top), (2, middle), (nil, middle), (3, middle), (4, bottom), (2, bottom)],
            selectedIndex: 3,
            visibleRect: middle
        )
        #expect(order == [3, 2, 1, 4])
    }

    @Test("A batch captures every window once, with at most three in flight")
    func limitsConcurrentCaptures() async {
        let ids = Array(UInt32(1)...24)
        var finished: [UInt32] = []
        var active = 0
        var peak = 0
        await WindowThumbnailService.processBatch(windowIDs: ids) { id in
            active += 1
            peak = max(peak, active)
            await Task.yield()
            finished.append(id)
            active -= 1
        }
        #expect(peak <= 3)
        #expect(finished.sorted() == ids)
    }

    @Test("Cancelling a batch stops scheduling queued windows")
    func cancelsPendingCaptures() async {
        var started = 0
        let batch = Task { @MainActor in
            await WindowThumbnailService.processBatch(windowIDs: Array(UInt32(1)...24)) { _ in
                started += 1
                await Task.yield()
            }
        }
        batch.cancel()
        await batch.value
        #expect(started == 0)
    }
}
