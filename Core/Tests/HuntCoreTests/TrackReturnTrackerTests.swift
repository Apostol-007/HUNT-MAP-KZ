import XCTest
@testable import HuntCore

final class TrackReturnTrackerTests: XCTestCase {
    func testNoTeleportAtCrossing() throws {
        let a = GeoPoint(43,76)
        let b = GeoPoint(43.001,76)
        let c = GeoPoint(43.001,76.001)
        var tracker = try XCTUnwrap(TrackReturnTracker(points:[a,b,c,a]))
        let now = Date()
        let first = tracker.update(position:a,accuracy:5,timestamp:now)
        XCTAssertGreaterThan(first.remaining,100)
        XCTAssertFalse(first.arrived)
        let repeatFix = tracker.update(position:a,accuracy:5,timestamp:now)
        XCTAssertEqual(first.remaining,repeatFix.remaining)
    }
    func testRejectShortAndConfirmDeviation() throws {
        let a = GeoPoint(43,76)
        let b = GeoPoint(43.001,76)
        XCTAssertNil(TrackReturnTracker(points:[a,a]))
        var tracker = try XCTUnwrap(TrackReturnTracker(points:[a,b]))
        let far = GeoPoint(43,76.003)
        let now = Date()
        XCTAssertNotEqual(tracker.update(position:far,accuracy:5,timestamp:now).status,.offTrack)
        XCTAssertNotEqual(tracker.update(position:far,accuracy:5,timestamp:now.addingTimeInterval(1)).status,.offTrack)
        XCTAssertEqual(tracker.update(position:far,accuracy:5,timestamp:now.addingTimeInterval(2)).status,.offTrack)
    }
    func testLongSegmentDoesNotReportFalseDeviationAfterGap() throws {
        let a = GeoPoint(43,76), b = GeoPoint(43.01,76)
        var tracker = try XCTUnwrap(TrackReturnTracker(points: [a,b]))
        let now = Date()
        _ = tracker.update(position:a,accuracy:5,timestamp:now)
        let result = tracker.update(position:GeoPoint(43.005,76),accuracy:5,timestamp:now.addingTimeInterval(60))
        XCTAssertEqual(result.status,.following)
        XCTAssertEqual(try XCTUnwrap(result.deviation),0,accuracy:0.1)
        XCTAssertGreaterThan(result.remaining,1000)
    }
    func testDeviationRequiresConsecutiveFixesWithoutLongGap() throws {
        var tracker = try XCTUnwrap(TrackReturnTracker(points:[GeoPoint(43,76),GeoPoint(43.001,76)]))
        let far = GeoPoint(43,76.003), now = Date()
        for offset in [0.0,1,60,61] {
            XCTAssertNotEqual(tracker.update(position:far,accuracy:5,timestamp:now.addingTimeInterval(offset)).status,.offTrack)
        }
        XCTAssertEqual(tracker.update(position:far,accuracy:5,timestamp:now.addingTimeInterval(62)).status,.offTrack)
    }
    func testAntimeridianProjection() throws {
        let a = GeoPoint(0,179.999), b = GeoPoint(0,-179.999)
        var tracker = try XCTUnwrap(TrackReturnTracker(points:[a,b]))
        let now = Date()
        _ = tracker.update(position:a,accuracy:5,timestamp:now)
        let result = tracker.update(position:GeoPoint(0,-180),accuracy:5,timestamp:now.addingTimeInterval(60))
        XCTAssertEqual(try XCTUnwrap(result.deviation),0,accuracy:0.1)
        XCTAssertEqual(result.status,.following)
    }
}
