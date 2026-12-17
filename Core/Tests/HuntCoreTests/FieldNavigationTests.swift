import XCTest
@testable import HuntCore

final class FieldNavigationTests: XCTestCase {
    func testCardinalBearingsAndWrap() {
        let origin = GeoPoint(0,0)
        XCTAssertEqual(FieldNavigation.bearing(from: origin,to:GeoPoint(1,0))!,0,accuracy:0.001)
        XCTAssertEqual(FieldNavigation.bearing(from: origin,to:GeoPoint(0,1))!,90,accuracy:0.001)
        XCTAssertEqual(FieldNavigation.bearing(from: origin,to:GeoPoint(-1,0))!,180,accuracy:0.001)
        XCTAssertEqual(FieldNavigation.bearing(from: origin,to:GeoPoint(0,-1))!,270,accuracy:0.001)
        XCTAssertEqual(FieldNavigation.bearing(from:GeoPoint(0,179),to:GeoPoint(0,-179))!,90,accuracy:0.001)
        XCTAssertNil(FieldNavigation.bearing(from:origin,to:origin))
        XCTAssertNil(FieldNavigation.bearing(from:origin,to:GeoPoint(0,180)))
        XCTAssertNil(FieldNavigation.bearing(from:origin,to:GeoPoint(100,0)))
        XCTAssertEqual(FieldNavigation.relativeTurn(target:5,heading:355),10)
        XCTAssertEqual(FieldNavigation.relativeTurn(target:355,heading:5),-10)
        XCTAssertNil(FieldNavigation.relativeTurn(target:0,heading:.nan))
    }
    func testReturnEstimateRequiresAdequateContinuousRecording() {
        XCTAssertEqual(FieldNavigation.returnDuration(distance:1200,movingSpeed:1,movingSeconds:1200,hasGap:false),1200)
        XCTAssertNil(FieldNavigation.returnDuration(distance:1200,movingSpeed:1,movingSeconds:1200,hasGap:true))
        XCTAssertNil(FieldNavigation.returnDuration(distance:1200,movingSpeed:1,movingSeconds:30,hasGap:false))
        XCTAssertNil(FieldNavigation.returnDuration(distance:1200,movingSpeed:0,movingSeconds:1200,hasGap:false))
        XCTAssertNil(FieldNavigation.returnDuration(distance:1200,movingSpeed:nil,movingSeconds:1200,hasGap:false))
    }
}
