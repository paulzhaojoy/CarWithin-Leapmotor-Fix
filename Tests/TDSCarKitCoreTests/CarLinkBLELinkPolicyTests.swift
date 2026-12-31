import Foundation
import XCTest
@testable import TDSCarKitCore

final class CarLinkBLELinkPolicyTests: XCTestCase {
    private func error(domain: String, code: Int) -> NSError {
        NSError(domain: domain, code: code)
    }

    func testPairingErrorsAreClassifiedFromCoreBluetoothCodes() {
        XCTAssertEqual(CarLinkBLELinkFailure(error: error(domain: "CBErrorDomain", code: 14)), .pairingLost)
        XCTAssertEqual(CarLinkBLELinkFailure(error: error(domain: "CBErrorDomain", code: 15)), .encryptionFailed)
        XCTAssertEqual(CarLinkBLELinkFailure(error: error(domain: "CBATTErrorDomain", code: 14)), .pairingLost)
        XCTAssertEqual(CarLinkBLELinkFailure(error: error(domain: "CBATTErrorDomain", code: 15)), .encryptionFailed)
        XCTAssertTrue(CarLinkBLELinkFailure.pairingLost.isPairingRelated)
        XCTAssertTrue(CarLinkBLELinkFailure.encryptionFailed.isPairingRelated)
    }

    func testOtherErrorsKeepDomainAndCodeWithoutPairingGuidance() {
        let timeout = CarLinkBLELinkFailure(error: error(domain: "CBErrorDomain", code: 6))
        XCTAssertEqual(timeout, .other(domain: "CBErrorDomain", code: 6))
        XCTAssertFalse(timeout.isPairingRelated)
        XCTAssertNil(CarLinkBLELinkPolicy.guidance(for: timeout))
        XCTAssertEqual(CarLinkBLELinkPolicy.finalStatus(for: timeout), "BLE 连接失败（CBErrorDomain 6）")

        let missing = CarLinkBLELinkFailure(error: nil)
        XCTAssertEqual(missing, .other(domain: "", code: 0))
        XCTAssertEqual(CarLinkBLELinkPolicy.finalStatus(for: missing), "BLE 连接失败（未返回系统错误码）")
    }

    func testOnlyEncryptionTimeoutsRetryAndOnlyUntilLimit() {
        XCTAssertTrue(CarLinkBLELinkPolicy.shouldRetry(.encryptionFailed, retries: 0))
        XCTAssertTrue(CarLinkBLELinkPolicy.shouldRetry(.encryptionFailed, retries: 1))
        XCTAssertFalse(CarLinkBLELinkPolicy.shouldRetry(.encryptionFailed, retries: 2))
        XCTAssertFalse(CarLinkBLELinkPolicy.shouldRetry(.pairingLost, retries: 0))
        XCTAssertFalse(CarLinkBLELinkPolicy.shouldRetry(.other(domain: "CBErrorDomain", code: 6), retries: 0))
        XCTAssertEqual(CarLinkBLELinkPolicy.maxEncryptionRetries, 2)
    }

    func testGuidanceIsActionableForPairingLossAndEncryptionTimeout() throws {
        let lost = try XCTUnwrap(CarLinkBLELinkPolicy.guidance(for: .pairingLost))
        XCTAssertTrue(lost.contains("忽略此设备"))
        XCTAssertTrue(lost.contains("重新扫描"))
        let encryption = try XCTUnwrap(CarLinkBLELinkPolicy.guidance(for: .encryptionFailed))
        XCTAssertTrue(encryption.contains("CarLink"))
        XCTAssertTrue(CarLinkBLELinkPolicy.finalStatus(for: .pairingLost).contains("14"))
        XCTAssertTrue(CarLinkBLELinkPolicy.finalStatus(for: .encryptionFailed).contains("15"))
        XCTAssertTrue(CarLinkBLELinkPolicy.retryStatus(nextAttempt: 2, totalAttempts: 3).contains("2/3"))
        XCTAssertFalse(CarLinkBLELinkPolicy.recoverySteps.isEmpty)
    }
}
