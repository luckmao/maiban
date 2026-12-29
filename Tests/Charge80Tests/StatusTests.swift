import XCTest
@testable import Charge80

final class StatusTests: XCTestCase {
    func fixture(enabled: Bool = true, supported: Bool = true, once: String = "null", percent: Int = 100) throws -> BatteryStatus {
        let data = """
        {"charging":{"allowCharging":false,"useAdapter":true,"pluggedIn":true},
        "battery":{"currentChargePercent":\(percent),"state":"notCharging","chargeRateWatts":0},
        "configuration":{"enabled":\(enabled),"upperLimitPercent":80,"lowerLimitPercent":78,"chargeOnceTargetPercent":\(once)},
        "compatibility":{"chargingControl":\(supported),"chargeControlMode":"legacy"}}
        """.data(using: .utf8)!
        return try JSONDecoder().decode(BatteryStatus.self, from: data)
    }
    func testAboveLimitDoesNotClaimItDischarges() throws {
        XCTAssertTrue(try fixture().detail.contains("不会强制放电"))
        XCTAssertTrue(try fixture().headline.contains("已暂停充电"))
    }
    func testUnsupportedCannotShowActiveProtection() throws {
        XCTAssertEqual(try fixture(supported: false).headline, "当前系统不支持限充")
    }
    func testFullOnceAndPauseAreDistinct() throws {
        XCTAssertEqual(try fixture(once: "100").headline, "本次充满至 100%")
        XCTAssertEqual(try fixture(enabled: false).headline, "限充已暂停")
    }
    func testHysteresisText() throws {
        XCTAssertTrue(try fixture(percent: 75).detail.contains("低于 78%"))
    }
    func testRejectUnexpectedCommandArguments() {
        XCTAssertNil(ChargeCommand.limit(0).arguments)
        XCTAssertNil(ChargeCommand.limit(101).arguments)
        XCTAssertEqual(ChargeCommand.limit(80).arguments, ["limit", "80"])
    }
    func testActionsAndSelectionMatchTheBackend() throws {
        let normal = try fixture(percent: 79)
        XCTAssertEqual(normal.availableLimits, [60, 70, 80, 85, 90, 95])
        XCTAssertEqual(normal.limitHint, "低于 78% 恢复充电")
        XCTAssertEqual(try fixture(enabled: false).limitHint, "选择上限即可恢复限充")
        XCTAssertEqual(try fixture(once: "100").limitHint, "充满后恢复 80% 上限")
        XCTAssertEqual(ChargeCommand.fullOnce.arguments, ["charge", "full"])
        XCTAssertEqual(ChargeCommand.cancelFull.arguments, ["charge", "cancel"])
        XCTAssertEqual(ChargeCommand.pause.arguments, ["disable"])
    }
    func testInvalidStatusIsNotSuccess() {
        XCTAssertThrowsError(try JSONDecoder().decode(BatteryStatus.self, from: Data("{}".utf8)))
    }
}
