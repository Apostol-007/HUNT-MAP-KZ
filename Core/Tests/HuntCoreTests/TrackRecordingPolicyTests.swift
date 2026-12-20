import XCTest
@testable import HuntCore

final class TrackRecordingPolicyTests: XCTestCase {
    func testMovementAndKeepAlive() {
        XCTAssertFalse(TrackRecordingPolicy.shouldStore(distance: 2, elapsed: 1, minimumDistance: 5))
        XCTAssertTrue(TrackRecordingPolicy.shouldStore(distance: 5, elapsed: 1, minimumDistance: 5))
        XCTAssertFalse(TrackRecordingPolicy.shouldStore(distance: 50, elapsed: 0.5, minimumDistance: 5))
        XCTAssertTrue(TrackRecordingPolicy.shouldStore(distance: 0, elapsed: 60, minimumDistance: 5))
        XCTAssertFalse(TrackRecordingPolicy.shouldStore(distance: .nan, elapsed: 90, minimumDistance: 5))
    }
    func testGradualClimbIsCounted() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let samples = (0...100).map { i in
            TrackSample(point: GeoPoint(43 + Double(i) * 0.0001, 77), time: start.addingTimeInterval(Double(i) * 10),
                        accuracy: 5, altitude: 1000 + Double(i), speed: nil, segmentStart: i == 0)
        }
        let result = TrackStatistics.calculate(samples)
        XCTAssertEqual(result.ascent ?? -1, 100, accuracy: 0.001)
        XCTAssertEqual(result.descent ?? -1, 0, accuracy: 0.001)
    }
}
