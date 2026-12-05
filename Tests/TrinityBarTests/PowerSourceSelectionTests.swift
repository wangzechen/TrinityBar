import IOKit.ps
import XCTest
@testable import TrinityBar

final class PowerSourceSelectionTests: XCTestCase {
    private let internalType = kIOPSInternalBatteryType as String
    private let upsType = kIOPSUPSType as String
    private let typeKey = kIOPSTypeKey as String
    private let presentKey = kIOPSIsPresentKey as String
    private let nameKey = kIOPSNameKey as String

    private func internalBattery(present: Bool? = true) -> [String: Any] {
        var desc: [String: Any] = [typeKey: internalType, nameKey: "InternalBattery-0", kIOPSCurrentCapacityKey as String: 80]
        if let present { desc[presentKey] = present }
        return desc
    }

    private func ups() -> [String: Any] {
        [typeKey: upsType, nameKey: "Back-UPS", presentKey: true, kIOPSCurrentCapacityKey as String: 15]
    }

    private func selectedName(_ list: [[String: Any]]) -> String? {
        BatteryMonitor.selectInternalBattery(list)?[nameKey] as? String
    }

    func testEmptyListMeansNoBattery() {
        XCTAssertNil(BatteryMonitor.selectInternalBattery([]))
    }

    func testUPSOnlyDesktopMeansNoBattery() {
        XCTAssertNil(BatteryMonitor.selectInternalBattery([ups()]))
    }

    func testInternalBatteryIsChosenEvenWhenUPSIsListedFirst() {
        XCTAssertEqual(selectedName([ups(), internalBattery()]), "InternalBattery-0")
        XCTAssertEqual(selectedName([internalBattery(), ups()]), "InternalBattery-0")
    }

    func testBatteryReportedAsNotPresentIsIgnored() {
        XCTAssertNil(BatteryMonitor.selectInternalBattery([internalBattery(present: false)]))
        XCTAssertNil(BatteryMonitor.selectInternalBattery([ups(), internalBattery(present: false)]))
    }

    func testMissingPresentFlagCountsAsPresent() {
        XCTAssertEqual(selectedName([internalBattery(present: nil)]), "InternalBattery-0")
    }

    func testUntypedSourceIsIgnored() {
        XCTAssertNil(BatteryMonitor.selectInternalBattery([[nameKey: "Mystery", kIOPSCurrentCapacityKey as String: 50]]))
    }

    // MARK: - Charge hold reason

    private func acDesc(charging: Bool, extra: [String: Any] = [:]) -> [String: Any] {
        var d: [String: Any] = [
            kIOPSPowerSourceStateKey as String: kIOPSACPowerValue as String,
            kIOPSIsChargingKey as String: charging,
        ]
        d.merge(extra) { $1 }
        return d
    }

    func testNoHoldWhileChargingOrOnBattery() {
        XCTAssertNil(BatteryMonitor.chargeHoldReason(description: acDesc(charging: true)))
        XCTAssertNil(BatteryMonitor.chargeHoldReason(description: [
            kIOPSPowerSourceStateKey as String: kIOPSBatteryPowerValue as String,
            kIOPSIsChargingKey as String: false,
        ]))
    }

    func testChargedOptimizedAndGenericHold() {
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, extra: [kIOPSIsChargedKey as String: true])), .charged)
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, extra: ["Optimized Battery Charging Engaged": true])), .optimized)
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: acDesc(charging: false)), .onHold)
    }

    func testOptimizedWinsOverCharged() {
        let d = acDesc(charging: false, extra: [kIOPSIsChargedKey as String: true, "Optimized Battery Charging Engaged": true])
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: d), .optimized)
    }

    // MARK: - Charge limit (macOS 26.4+)

    private func acDesc(charging: Bool, percent: Int, extra: [String: Any] = [:]) -> [String: Any] {
        acDesc(charging: charging, extra: [
            kIOPSCurrentCapacityKey as String: percent,
            kIOPSMaxCapacityKey as String: 100,
        ].merging(extra) { $1 })
    }

    func testChargeLimitReachedWinsOverChargedButNotOptimized() {
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, percent: 84), chargeLimit: 80), .chargeLimit(80))
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, percent: 79), chargeLimit: 80), .chargeLimit(80))
        XCTAssertEqual(
            BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, percent: 80, extra: [kIOPSIsChargedKey as String: true]), chargeLimit: 80),
            .chargeLimit(80)
        )
        XCTAssertEqual(
            BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, percent: 80, extra: ["Optimized Battery Charging Engaged": true]), chargeLimit: 80),
            .optimized
        )
        XCTAssertEqual(ChargeHoldReason.chargeLimit(80).shortText, "Charged to 80% Limit")
    }

    func testChargeLimitBelowLevelIsNotTheReason() {
        // Paused well under the limit (e.g. temperature): don't blame the limit.
        XCTAssertEqual(BatteryMonitor.chargeHoldReason(description: acDesc(charging: false, percent: 60), chargeLimit: 80), .onHold)
        XCTAssertNil(BatteryMonitor.chargeHoldReason(description: acDesc(charging: true, percent: 70), chargeLimit: 80))
    }

    /// Captured from macOS 27.2 with Charge Limit set to 80% in System Settings.
    private let capturedChargingPreferences = Data(base64Encoded: "YnBsaXN0MDDSAQIDBF8QD2Jvb3RTZXNzaW9uVVVJRFhwb2xpY2llc18QJEFBRTkwRENBLUZGNkYtNDNBNS05RkYwLUI2REZFOTI5NEM5OE8RAi5icGxpc3QwMNQBAgMEBQYHClgkdmVyc2lvblkkYXJjaGl2ZXJUJHRvcFgkb2JqZWN0cxIAAYagXxAPTlNLZXllZEFyY2hpdmVy0QgJVHJvb3SAAagLDBIkJSkvM1UkbnVsbNINDg8RWk5TLm9iamVjdHNWJGNsYXNzoRCAAoAH2RMUFQ4WFxgZGhscHR4fICAfI1ZyZWFzb25Vb3duZXJYc29jbGltaXRVZHJhaW5adGVybWluYXRlZF5ub0NoYXJnZVRvRnVsbF1pc0VuZE9mQ2hhcmdlVXRva2VugAMRwTAQUIAGCQgICYAEXxARbWFudWFsQ2hhcmdlTGltaXTSJg4nKFxOUy51dWlkYnl0ZXNPEBBrEWReJGBNKpJk4MAGmkitgAXSKissLVokY2xhc3NuYW1lWCRjbGFzc2VzVk5TVVVJRKIsLlhOU09iamVjdNIqKzAxXxAQQ2hhcmdlQ3RybFBvbGljeaIyLl8QEENoYXJnZUN0cmxQb2xpY3nSKis0NV5OU011dGFibGVBcnJheaM0Ni5XTlNBcnJheQAIABEAGgAkACkAMgA3AEkATABRAFMAXABiAGcAcgB5AHsAfQB/AJIAmQCfAKgArgC5AMgA1gDcAN4A4QDjAOUA5gDnAOgA6QDrAP8BBAERASQBJgErATYBPwFGAUkBUgFXAWoBbQGAAYUBlAGYAAAAAAAAAgEAAAAAAAAANwAAAAAAAAAAAAAAAAAAAaAACAANAB8AKABPAAAAAAAAAgEAAAAAAAAABQAAAAAAAAAAAAAAAAAAAoE=")!

    func testManualChargeLimitFromCapturedPreferences() {
        XCTAssertEqual(BatteryMonitor.manualChargeLimit(preferences: capturedChargingPreferences), 80)
    }

    private func preferences(objects: [Any]) throws -> Data {
        let archive = try PropertyListSerialization.data(
            fromPropertyList: ["$archiver": "NSKeyedArchiver", "$objects": objects], format: .binary, options: 0)
        return try PropertyListSerialization.data(fromPropertyList: ["policies": archive], format: .binary, options: 0)
    }

    func testManualChargeLimitIgnoresMissingOrUnexpectedPolicies() throws {
        // No limit set: powerd keeps an empty policies array.
        XCTAssertNil(BatteryMonitor.manualChargeLimit(preferences: try preferences(objects: ["$null", ["NS.objects": [Any]()]])))
        // Another kind of policy with a soclimit is not the user's Charge Limit.
        XCTAssertNil(BatteryMonitor.manualChargeLimit(preferences: try preferences(objects: ["$null", ["soclimit": 80], "someOtherReason"])))
        XCTAssertNil(BatteryMonitor.manualChargeLimit(preferences: try preferences(objects: ["$null", ["soclimit": 80, "terminated": true], "manualChargeLimit"])))
        XCTAssertNil(BatteryMonitor.manualChargeLimit(preferences: try preferences(objects: ["$null", ["soclimit": 100], "manualChargeLimit"])))
        XCTAssertEqual(BatteryMonitor.manualChargeLimit(preferences: try preferences(objects: ["$null", ["soclimit": 85], "manualChargeLimit"])), 85)
        XCTAssertNil(BatteryMonitor.manualChargeLimit(preferences: Data("not a plist".utf8)))
    }

    // MARK: - Battery temperature

    func testTemperatureIsCentiCelsius() {
        XCTAssertEqual(BatteryMonitor.batteryTemperatureCelsius(raw: 3120)!, 31.2, accuracy: 1e-9)
        XCTAssertNil(BatteryMonitor.batteryTemperatureCelsius(raw: 0))
        XCTAssertNil(BatteryMonitor.batteryTemperatureCelsius(raw: 9_000))
    }
}
