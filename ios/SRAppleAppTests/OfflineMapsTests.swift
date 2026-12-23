import MapLibre
import XCTest
@testable import SRAppleApp

/// Maps kept on the phone, against MapLibre's own store. Nothing here fetches:
/// a pack is only a place in the store until it is told to start.
final class OfflineMapsTests: XCTestCase {

    /// A pack made by hand is what one is once it has been removed, and raises
    /// at anything asked of it but its state.
    @MainActor func testAMapThatHasGoneIsAskedNothing() {
        let maps = OfflineMaps(), gone = MLNOfflinePack()
        maps.adopt([gone])
        maps.update(gone)
        XCTAssertTrue(maps.states.isEmpty)
    }

    /// "Remove" on a trip lets every day's map go in one touch.
    @MainActor func testMapsLetGoTogetherAreGone() async throws {
        let maps = OfflineMaps(), ids = ["test:one", "test:two", "test:three"]
        for id in ids { try await keep(id) }
        try await until("the maps were not kept") { ids.allSatisfy { id in maps.saved.contains { $0.routeId == id } } }
        ids.forEach { maps.delete($0) }
        // Each going was told of a turn later, when the rest had gone as well.
        try await Task.sleep(for: .seconds(0.5))
        XCTAssertFalse(maps.saved.contains { ids.contains($0.routeId) })
        XCTAssertTrue(ids.allSatisfy { maps.state(for: $0) == .none })
    }

    @MainActor private func keep(_ id: String) async throws {
        let square = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: 54.90, longitude: -1.39),
                                         ne: CLLocationCoordinate2D(latitude: 54.91, longitude: -1.38))
        let region = MLNTilePyramidOfflineRegion(styleURL: SRMapStyle.url, bounds: square, fromZoomLevel: 10, toZoomLevel: 10)
        let context = try JSONEncoder().encode(["routeId": id, "name": id])
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            MLNOfflineStorage.shared.addPack(for: region, withContext: context) { _, error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    @MainActor private func until(_ why: String, _ done: () -> Bool) async throws {
        for _ in 0..<100 where !done() { try await Task.sleep(for: .seconds(0.1)) }
        XCTAssertTrue(done(), why)
    }
}
