import XCTest
@testable import HuntCore

final class GPSContinuityFilterTests: XCTestCase {
    func testRejectsIsolatedJumpAndAcceptsNormalFix() {
        var filter = GPSContinuityFilter()
        let t = Date()
        func fix(_ lat: Double, _ seconds: Double) -> GPSFix {
            GPSFix(position: GeoPoint(lat, 76), accuracyMeters: 5, timestamp: t.addingTimeInterval(seconds))
        }
        XCTAssertTrue(filter.accept(fix(43, 0)))
        XCTAssertFalse(filter.accept(fix(44, 1)))
        XCTAssertTrue(filter.accept(fix(43.0001, 2)))
        XCTAssertFalse(filter.accept(fix(43.0001, 2)))
    }
    func testReacquisitionAndLongGap() {
        var filter = GPSContinuityFilter()
        let t = Date()
        func fix(_ lat: Double, _ seconds: Double) -> GPSFix {
            GPSFix(position: GeoPoint(lat, 76), accuracyMeters: 5, timestamp: t.addingTimeInterval(seconds))
        }
        XCTAssertTrue(filter.accept(fix(43, 0)))
        XCTAssertFalse(filter.accept(fix(44, 1)))
        XCTAssertTrue(filter.accept(fix(44.00001, 3)))
        XCTAssertTrue(filter.accept(fix(45, 124)))
    }
}
