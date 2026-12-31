import Foundation
import XCTest
@testable import TDSCarKitCore

final class CarLinkNetworkLeaseTests: XCTestCase {
    func testLongerHandoffGraceStillRejectsChangedAddressAndDoesNotReviveInvalidSession() {
        var lease = CarLinkNetworkLease(expectedAddress: "192.168.1.2", missingGraceSeconds: 12)
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 0), .temporarilyMissing)
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 8), .temporarilyMissing)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.1.2", now: 9), .valid)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.2.2", now: 10), .invalidated)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.1.2", now: 11), .invalidated)
    }
    func testAddressChangeInvalidatesOldSessionImmediately() {
        var lease = CarLinkNetworkLease(expectedAddress: "192.168.1.2")
        XCTAssertEqual(lease.observe(currentAddress: "192.168.1.2", now: 10), .valid)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.2.2", now: 11), .invalidated)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.1.2", now: 12), .invalidated)
    }

    func testBriefLossCanRecoverAndResetsGrace() {
        var lease = CarLinkNetworkLease(expectedAddress: "192.168.1.2")
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 10), .temporarilyMissing)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.1.2", now: 12.9), .valid)
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 14), .temporarilyMissing)
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 16.9), .temporarilyMissing)
    }

    func testSustainedLossInvalidatesAtDeadline() {
        var lease = CarLinkNetworkLease(expectedAddress: "192.168.1.2")
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 10), .temporarilyMissing)
        XCTAssertEqual(lease.observe(currentAddress: nil, now: 13), .invalidated)
        XCTAssertEqual(lease.observe(currentAddress: "192.168.1.2", now: 14), .invalidated)
    }

    func testProvisionedCapabilityPresentAndAbsent() throws {
        for allowed in [false, true] {
            let entries: [String: Any] = allowed ? ["com.apple.developer.networking.HotspotConfiguration": true] : [:]
            let xml = try PropertyListSerialization.data(fromPropertyList: ["Entitlements": entries], format: .xml, options: 0)
            // 模拟 CMS 前后封装，不包含任何真实描述文件或证书。
            let profile = Data([0x30, 0x82]) + xml + Data([0, 1])
            XCTAssertEqual(CarLinkWiFiProvisioning.allowsHotspotConfiguration(profile: profile), allowed)
        }
    }

    func testUnknownProfileDoesNotClaimCapability() {
        XCTAssertNil(CarLinkWiFiProvisioning.allowsHotspotConfiguration(profile: Data()))
        XCTAssertNil(CarLinkWiFiProvisioning.allowsHotspotConfiguration(profile: Data(repeating: 0, count: 2 * 1024 * 1024 + 1)))
    }
}

final class CarLinkHandoffTests: XCTestCase {
    func testA10ServiceChangeAfterDeliveryDoesNotCancelConnectedLink() {
        let keep = CarLinkHandoffPolicy.keepLinkAfterServiceChange(delivered: true, connected: true, now: 21.03, deadline: 91.25)
        XCTAssertTrue(keep)
        XCTAssertTrue(CarLinkHandoffPolicy.canStart(kind: 1001, held: keep, now: 21.41, deadline: 91.25))
    }
    func testDisconnectBeforeConfirmationOrDuringDismissalBlocksDirectStart() {
        for t in [21.41, 21.68, 22.32] {
            XCTAssertFalse(CarLinkHandoffPolicy.canStart(kind: 1001, held: false, now: t, deadline: 91.25))
        }
    }
    func testServiceChangeBeforeDeliveryOrAfterExpiry() {
        for (delivered, connected, now) in [(false,true,1), (true,false,2), (true,true,90)] {
            XCTAssertFalse(CarLinkHandoffPolicy.keepLinkAfterServiceChange(delivered: delivered, connected: connected, now: Double(now), deadline: 90))
        }
    }
    func testHotspotIsIndependentOfBLEButStillExpires() {
        XCTAssertTrue(CarLinkHandoffPolicy.canStart(kind: 1002, held: false, now: 13, deadline: 90))
        for kind in [1001,1002] {
            XCTAssertFalse(CarLinkHandoffPolicy.canStart(kind: kind, held: true, now: 90, deadline: 90))
        }
    }
}
