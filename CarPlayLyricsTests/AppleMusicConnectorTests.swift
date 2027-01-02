import XCTest
@testable import CarPlayLyrics

final class AppleMusicConnectorTests: XCTestCase {
    func testTrackIDsCannotClash() {
        XCTAssertEqual(AppleMusicConnector.trackID(storeID: "123", persistentID: 9), "apple:123")
        XCTAssertEqual(AppleMusicConnector.trackID(storeID: "", persistentID: 9), "apple:library:9")
        XCTAssertEqual(AppleMusicConnector.trackID(storeID: "0", persistentID: 9), "apple:library:9")
    }

    func testUnknownPositionCountsAsTheStart() {
        XCTAssertEqual(AppleMusicConnector.milliseconds(1.2345), 1235)
        XCTAssertEqual(AppleMusicConnector.milliseconds(.nan), 0)
        XCTAssertEqual(AppleMusicConnector.milliseconds(-1), 0)
    }
}
