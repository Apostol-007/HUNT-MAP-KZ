import XCTest
@testable import HuntCore

final class TerrainProfileTests: XCTestCase {
    func testGradeDoesNotCrossMissingSample() {
        let profile = TerrainProfile(samples: [
            .init(distance: 0, elevation: 100),
            .init(distance: 100, elevation: 110),
            .init(distance: 200, elevation: nil),
            .init(distance: 300, elevation: 200),
            .init(distance: 400, elevation: 180),
            .init(distance: 400, elevation: 190)
        ])
        XCTAssertEqual(profile.grades.count, 2)
        XCTAssertEqual(profile.grades[0], 10, accuracy: 0.001)
        XCTAssertEqual(profile.grades[1], -20, accuracy: 0.001)
    }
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
