import XCTest
@testable import SRAppleApp

/// Everyone's day as a line (`Family/FamilyDayMath.swift`).
final class FamilyDayMathTests: XCTestCase {
    private func sample(_ minutes: Double, km: Double, lat: Double = 54.5) -> FamilyDayMath.Sample {
        .init(t: minutes * 60, km: km, lat: lat, lon: -1.5)
    }

    func testASchoolDayIsAPlateauNotTwoBlips() {
        let day = FamilyDayMath.day([
            sample(0, km: 0), sample(5, km: 1, lat: 54.509), sample(8, km: 2, lat: 54.518),
            // Six hours of nothing, and then the walk home from the same gate.
            sample(368, km: 2, lat: 54.5181), sample(373, km: 1, lat: 54.509), sample(378, km: 0),
        ], end: 400 * 60)
        XCTAssertEqual(day.stretches.count, 1)
        XCTAssertTrue(day.gaps.isEmpty)
        XCTAssertEqual(FamilyDayMath.km(day, at: 200 * 60) ?? 0, 2, accuracy: 0.01)
        XCTAssertEqual(FamilyDayMath.km(day, at: 399 * 60) ?? 9, 0, accuracy: 0.01, "home until heard otherwise")
    }

    func testASilenceTheyMovedInIsNotDrawnAsKnown() {
        let day = FamilyDayMath.day([sample(0, km: 0), sample(40, km: 9, lat: 54.58), sample(42, km: 9.2, lat: 54.582)], end: 50 * 60)
        XCTAssertEqual(day.stretches.count, 2)
        XCTAssertEqual(day.gaps.count, 1)
        XCTAssertNil(FamilyDayMath.km(day, at: 20 * 60))
    }

    func testAwayAndUnheardFromIsHeldForAnHourOnly() {
        let day = FamilyDayMath.day([sample(0, km: 3), sample(5, km: 3)], end: 300 * 60)
        XCTAssertNotNil(FamilyDayMath.km(day, at: 60 * 60))
        XCTAssertNil(FamilyDayMath.km(day, at: 120 * 60))
    }

    func testFirstHeardFromAtHomeMeansHomeSinceTheMorning() {
        let day = FamilyDayMath.day([sample(120, km: 0), sample(125, km: 1, lat: 54.509)], end: 130 * 60)
        XCTAssertEqual(FamilyDayMath.km(day, at: 0) ?? 9, 0, accuracy: 0.01)
        XCTAssertNil(FamilyDayMath.km(FamilyDayMath.day([sample(120, km: 5)], end: 130 * 60), at: 60 * 60))
    }

    func testHeightIsSharedCappedAndFlatAtHome() {
        XCTAssertEqual(FamilyDayMath.height(km: 0.1, maxKm: 10), 0)
        XCTAssertEqual(FamilyDayMath.height(km: 10, maxKm: 10), 1, accuracy: 0.0001)
        XCTAssertEqual(FamilyDayMath.height(km: 50, maxKm: 10), 1)
    }

    func testTheCurveNeverPassesAPeakOrLeavesAPlateau() {
        let slopes = FamilyDayMath.slopes([.init(x: 0, y: 0), .init(x: 1, y: 5), .init(x: 2, y: 5), .init(x: 3, y: 1)])
        XCTAssertEqual(slopes[1], 0)
        XCTAssertEqual(slopes[2], 0)
        XCTAssertEqual(FamilyDayMath.slopes([.init(x: 0, y: 1)]), [0])
        XCTAssertEqual(FamilyDayMath.slopes([.init(x: 0, y: 0), .init(x: 2, y: 4)]), [2, 2])
    }

    func testHoursHaveRoomToBeRead() {
        XCTAssertEqual(FamilyDayMath.hourStep(span: 18 * 3600, width: 290, room: 46), 3)
        XCTAssertEqual(FamilyDayMath.hourStep(span: 2 * 3600, width: 290, room: 46), 1)
    }
}
