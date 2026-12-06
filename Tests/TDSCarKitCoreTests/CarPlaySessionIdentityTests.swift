import XCTest
@testable import TDSCarKitCore

final class CarPlaySessionIdentityTests: XCTestCase {
    func testAirPlaySuffixUsesLastTwoPublicKeyBytes() {
        XCTAssertEqual(CarPlaySessionIdentity.airPlaySuffix(publicKey: Data([0x01, 0x02, 0xAB, 0xCD])), "ABCD")
        XCTAssertEqual(CarPlaySessionIdentity.airPlaySuffix(publicKey: Data([0xAB, 0xCD])), "ABCD")
    }

    func testServiceNameRotatesWithSuffix() {
        let first = CarPlaySessionIdentity.serviceName(baseName: "CarWithin", suffix: "A1B2")
        let second = CarPlaySessionIdentity.serviceName(baseName: "CarWithin", suffix: "C3D4")
        XCTAssertEqual(first, "CarWithin A1B2")
        XCTAssertEqual(second, "CarWithin C3D4")
        XCTAssertNotEqual(first, second)
    }

    func testServiceNameIsStableForSameSuffix() {
        let first = CarPlaySessionIdentity.serviceName(baseName: "CarWithin", suffix: "A1B2")
        let second = CarPlaySessionIdentity.serviceName(baseName: "CarWithin", suffix: "A1B2")
        XCTAssertEqual(first, second)
    }

    func testServiceNameUppercasesAndLimitsSuffix() {
        XCTAssertEqual(CarPlaySessionIdentity.serviceName(baseName: "CarWithin", suffix: "abcd"),
                       "CarWithin ABCD")
        XCTAssertEqual(CarPlaySessionIdentity.serviceName(baseName: "CarWithin", suffix: "abcdefgh1234"),
                       "CarWithin ABCDEFGH")
    }

    func testLongMultibyteNameStaysWithinBonjourLimit() {
        let name = CarPlaySessionIdentity.serviceName(baseName: String(repeating: "车", count: 40), suffix: "A1B2")
        XCTAssertLessThanOrEqual(name.utf8.count, 63)
        XCTAssertTrue(name.hasSuffix(" A1B2"))
    }

    func testGeneratedSuffixesAreUniqueAcrossManyStarts() {
        let suffixes = (0..<1_000).map { _ in CarPlaySessionIdentity.newSuffix() }
        XCTAssertEqual(Set(suffixes).count, suffixes.count)
        XCTAssertTrue(suffixes.allSatisfy { $0.count == 8 })
    }

    func testSessionDeviceIDIsValidAndRotates() {
        let first = CarPlaySessionIdentity.deviceID(stableDeviceID: "02:03:04:05:06:07",
                                                    sessionUUID: UUID())
        let second = CarPlaySessionIdentity.deviceID(stableDeviceID: "02:03:04:05:06:07",
                                                     sessionUUID: UUID())
        XCTAssertNotEqual(first, second)
        XCTAssertTrue(first.hasPrefix("02:03:04:"))
        XCTAssertTrue(second.hasPrefix("02:03:04:"))
        XCTAssertEqual(first.split(separator: ":").count, 6)
        XCTAssertTrue(first.split(separator: ":").allSatisfy { $0.count == 2 })
    }
}
