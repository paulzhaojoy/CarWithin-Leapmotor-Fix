import Foundation
import XCTest
@testable import TDSCarKitCore

final class CarLinkWiFiJoinPolicyTests: XCTestCase {
    func testNoWiFiWhenPhoneHasNoAddress() {
        XCTAssertEqual(CarLinkWiFiJoinPolicy.classify(current: nil, baseline: "192.168.1.20"), .noWiFi)
        XCTAssertEqual(CarLinkWiFiJoinPolicy.classify(current: "", baseline: nil), .noWiFi)
        XCTAssertFalse(CarLinkWiFiJoinPolicy.shouldAutoContinue(current: nil, baseline: "192.168.1.20"))
        XCTAssertFalse(CarLinkWiFiJoinPolicy.shouldAutoContinue(current: "", baseline: nil))
    }

    func testJoinedWhenAddressDiffersFromBaseline() {
        XCTAssertEqual(CarLinkWiFiJoinPolicy.classify(current: "192.168.43.8", baseline: "192.168.1.20"),
                       .joined(address: "192.168.43.8"))
        XCTAssertEqual(CarLinkWiFiJoinPolicy.classify(current: "192.168.43.8", baseline: nil),
                       .joined(address: "192.168.43.8"))
        XCTAssertTrue(CarLinkWiFiJoinPolicy.shouldAutoContinue(current: "192.168.43.8", baseline: "192.168.1.20"))
        XCTAssertTrue(CarLinkWiFiJoinPolicy.shouldAutoContinue(current: "192.168.43.8", baseline: nil))
    }

    func testUnchangedWiFiDoesNotAutoContinue() {
        XCTAssertEqual(CarLinkWiFiJoinPolicy.classify(current: "192.168.1.20", baseline: "192.168.1.20"),
                       .unchanged(address: "192.168.1.20"))
        XCTAssertFalse(CarLinkWiFiJoinPolicy.shouldAutoContinue(current: "192.168.1.20", baseline: "192.168.1.20"))
    }

    func testWarningIsActionableOnlyWhenNotJoined() throws {
        let ssid = "Leapmotor_CarLink"
        XCTAssertNil(CarLinkWiFiJoinPolicy.warningMessage(for: .joined(address: "192.168.43.8"), ssid: ssid))

        let none = try XCTUnwrap(CarLinkWiFiJoinPolicy.warningMessage(for: .noWiFi, ssid: ssid))
        XCTAssertTrue(none.contains(ssid))
        XCTAssertTrue(none.contains("设置 → Wi-Fi"))

        let unchanged = try XCTUnwrap(CarLinkWiFiJoinPolicy.warningMessage(
            for: .unchanged(address: "192.168.1.20"), ssid: ssid))
        XCTAssertTrue(unchanged.contains(ssid))
        XCTAssertTrue(unchanged.contains("192.168.1.20"))
        XCTAssertTrue(unchanged.contains("仍然继续"))
    }
}
