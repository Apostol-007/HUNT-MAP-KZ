import XCTest
@testable import HuntCore

final class HGTGridTests: XCTestCase {
    func testNamingAndDimensions() {
        XCTAssertEqual(HGTGrid.filename(at: GeoPoint(-0.2, 76.8)), "S01E076.hgt")
        XCTAssertEqual(HGTGrid.origin(filename: "N43E076.hgt"), GeoPoint(43,76))
        XCTAssertNil(HGTGrid.origin(filename: "../N43E076.hgt"))
        XCTAssertNil(HGTGrid.dimension(bytes: 10))
    }
    func testSignedElevationAndNoData() {
        let n = 1201
        var data = Data(repeating: 0, count: n*n*2)
        let origin = GeoPoint(43,76)
        let point = GeoPoint(44,76)
        data[0] = 255; data[1] = 156
        XCTAssertEqual(HGTGrid.elevation(data: data, origin: origin, point: point), -100)
        data[0] = 128; data[1] = 0
        XCTAssertNil(HGTGrid.elevation(data: data, origin: origin, point: point))
        XCTAssertNil(HGTGrid.elevation(data: data, origin: origin, point: GeoPoint(45,76)))
    }
}
