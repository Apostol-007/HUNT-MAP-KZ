import XCTest
@testable import HuntCore

final class TravelProfileTests: XCTestCase {
    func testCosting() {
        XCTAssertEqual(OfflineRouteGraph.TravelMode.foot.costing, "pedestrian")
        XCTAssertEqual(OfflineRouteGraph.TravelMode.car.costing, "auto")
        XCTAssertEqual(OfflineRouteGraph.TravelMode.bicycle.costing, "bicycle")
        XCTAssertEqual(OfflineRouteGraph.TravelMode.offroad.costing, "auto")
    }
    func testLegacyGraphRejectsUnsupportedProfiles() {
        for mode in [OfflineRouteGraph.TravelMode.bicycle, .offroad] {
            XCTAssertThrowsError(try OfflineRouteGraph(geoJSON: Data(), mode: mode))
        }
    }
}
