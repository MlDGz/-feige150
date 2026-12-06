import XCTest
@testable import TDSCarKitCore

final class CarPlaySessionTerminationTests: XCTestCase {
    func testTeardownUsesSessionTargetAndCSeq() {
        let request = CarPlaySessionTermination.request(target: "rtsp://192.168.1.2/123", cseq: 7)
        XCTAssertEqual(String(data: request, encoding: .utf8),
                       "TEARDOWN rtsp://192.168.1.2/123 RTSP/1.0\r\nCSeq: 7\r\n\r\n")
    }

    func testTeardownFallsBackToWildcardAndPositiveCSeq() {
        let request = CarPlaySessionTermination.request(target: "", cseq: 0)
        XCTAssertEqual(String(data: request, encoding: .utf8),
                       "TEARDOWN * RTSP/1.0\r\nCSeq: 1\r\n\r\n")
    }
}
