import XCTest
@testable import SRAppleApp

/// One read for every page that is waiting on it.
///
/// Foundation only: `scripts/home-check.sh` runs this file on Linux too.
final class SharedReadTests: XCTestCase {

    /// Counts the reads, and holds each until it is let go.
    @MainActor private final class Site {
        var reads = 0
        var cancelled = false
        private var held: [CheckedContinuation<Void, Never>] = []

        func answer() async {
            reads += 1
            await withCheckedContinuation { held.append($0) }
            if Task.isCancelled { cancelled = true }
        }

        func letGo() {
            held.forEach { $0.resume() }
            held = []
        }
    }

    /// Until whatever has been started is as far on as it can get.
    @MainActor private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    /// Health opened while Home is reading, and Home then left.
    @MainActor func testAPageThatLeavesDoesNotTakeTheAnswerWithIt() async {
        let read = SharedRead(), site = Site()
        var health = false
        let home = Task { await read.join { await site.answer() } }
        await settle()
        let tab = Task { await read.join { await site.answer() }; health = true }
        await settle()
        home.cancel()
        await settle()
        XCTAssertEqual(site.reads, 1, "the second page waits for the first one’s read")
        XCTAssertFalse(health, "and is not told it has finished before it has")
        site.letGo()
        await tab.value
        XCTAssertTrue(health)
        XCTAssertFalse(site.cancelled)
    }

    @MainActor func testTheNextReadIsANewOne() async {
        let read = SharedRead(), site = Site()
        for expected in 1...2 {
            let page = Task { await read.join { await site.answer() } }
            await settle()
            site.letGo()
            await page.value
            XCTAssertEqual(site.reads, expected)
        }
    }

    /// Two pulls during a read that was already going: one more read, not two.
    @MainActor func testAPullReadsAgainOnce() async {
        let read = SharedRead(), site = Site()
        let first = Task { await read.join { await site.answer() } }
        await settle()
        let pulls = (0..<2).map { _ in Task { await read.join(again: true) { await site.answer() } } }
        await settle()
        XCTAssertEqual(site.reads, 1)
        site.letGo()
        await first.value
        await settle()
        XCTAssertEqual(site.reads, 2)
        site.letGo()
        for pull in pulls { await pull.value }
        XCTAssertEqual(site.reads, 2)
    }
}
