import XCTest
@testable import HuntCore

final class CoordinateParserTests: XCTestCase {
    func testDecimal() {
        XCTAssertEqual(CoordinateParser.point(latitude: "43,2567", longitude: "76.9284"), GeoPoint(43.2567, 76.9284))
        XCTAssertEqual(CoordinateParser.component("-0.5", latitude: true), -0.5)
    }
    func testAngular() {
        XCTAssertEqual(CoordinateParser.component("43°15′24.12″ N", latitude: true) ?? 0, 43.2567, accuracy: 0.000001)
        XCTAssertEqual(CoordinateParser.component("76°55.704′ E", latitude: false) ?? 0, 76.9284, accuracy: 0.000001)
        XCTAssertEqual(CoordinateParser.component("0°30′ S", latitude: true), -0.5)
    }
    func testInvalid() {
        for value in ["91", "90 1", "43 60", "43 15 60", "NaN", "-43 N", "43 E", "43.5 1", "N43N"] {
            XCTAssertNil(CoordinateParser.component(value, latitude: true), value)
        }
        XCTAssertNil(CoordinateParser.component("181", latitude: false))
    }
}
