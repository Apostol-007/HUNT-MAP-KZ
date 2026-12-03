import XCTest
@testable import HuntCore

final class TerrainProfileTests: XCTestCase {
    func testGapsDoNotCreateClimb() {
        let p = TerrainProfile(samples: [.init(distance: 0, elevation: 100), .init(distance: 30, elevation: 120), .init(distance: 60, elevation: nil), .init(distance: 90, elevation: 500), .init(distance: 120, elevation: 490)])
        XCTAssertEqual(p.ascent, 20)
        XCTAssertEqual(p.descent, 10)
        XCTAssertEqual(p.knownCount, 4)
    }
    func testBoundedSampling() throws {
        let p = try TerrainProfile.stations(points: [GeoPoint(43,76), GeoPoint(43,77)], limit: 50)
        XCTAssertEqual(p.count, 50)
        XCTAssertEqual(p.first?.distance, 0)
        XCTAssertEqual(p.last!.point.longitude, 77, accuracy: 0.000001)
    }
}
