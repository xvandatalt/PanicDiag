import XCTest
@testable import PanicDiag

final class PanicDiagTests: XCTestCase {
    private let parser = IPSLogParser()
    private let batchAnalyzer = BatchAnalyzer()

    func testParseIPSv2PanicFullPrs0ThreeMinuteReboot() {
        let sample = SampleLogsProvider.samples[0]
        let log = parser.parse(rawContent: sample.content, fileName: sample.fileName)

        XCTAssertEqual(log.kind, .panicFull)
        XCTAssertEqual(log.bugType, "210")
        XCTAssertEqual(log.productIdentifier, "iPhone14,2")
        XCTAssertTrue(log.deviceMarketingName.contains("iPhone 13 Pro"))
        XCTAssertEqual(log.uptimeSeconds, 182)
        XCTAssertTrue(log.isThreeMinuteRebootPattern)
        XCTAssertTrue(log.missingSensors.contains("Prs0"))
        XCTAssertEqual(log.primaryFinding?.code, "SENSOR_PRS0_CHARGING_FLEX")
        XCTAssertEqual(log.primaryFinding?.category, .chargingPortFlex)
        XCTAssertGreaterThanOrEqual(log.primaryFinding?.confidence ?? 0, 90)
    }

    func testParseBatterySensorTG0B() {
        let sample = SampleLogsProvider.samples[1]
        let log = parser.parse(rawContent: sample.content, fileName: sample.fileName)

        XCTAssertEqual(log.kind, .panicFull)
        XCTAssertTrue(log.missingSensors.contains("TG0B"))
        XCTAssertEqual(log.primaryFinding?.code, "SENSOR_TG0B_BATTERY")
        XCTAssertEqual(log.primaryFinding?.category, .batteryPower)
    }

    func testParseNANDANS2Panic() {
        let sample = SampleLogsProvider.samples[2]
        let log = parser.parse(rawContent: sample.content, fileName: sample.fileName)

        XCTAssertEqual(log.kind, .panicFull)
        XCTAssertEqual(log.primaryFinding?.code, "NAND_ANS2_STORAGE")
        XCTAssertEqual(log.primaryFinding?.severity, .critical)
    }

    func testParseResetCounterLog() {
        let sample = SampleLogsProvider.samples[3]
        let log = parser.parse(rawContent: sample.content, fileName: sample.fileName)

        XCTAssertEqual(log.kind, .resetCounter)
        XCTAssertEqual(log.bugType, "115")
        XCTAssertEqual(log.resetCount, 6)
        XCTAssertEqual(log.primaryFinding?.code, "RESET_COUNTER_EVENT")
        XCTAssertEqual(log.primaryFinding?.severity, .high)
    }

    func testParseHexSensorMaskMic2AndSMC() {
        let raw = """
        panic(cpu 0 caller 0xfffffff010101010): userspace watchdog timeout: no successful checkins from thermalmonitord
        Missing sensor(s): 0x20000
        Total system uptime: 181 seconds
        """
        let log = parser.parse(rawContent: raw, fileName: "panic-full-2026-04-01-101010.ips")
        XCTAssertEqual(log.kind, .panicFull)
        XCTAssertTrue(log.findings.contains(where: { $0.code == "SENSOR_MIC2_POWER_FLEX" }))
    }

    func testBatchAnalyzerDetectsRecurringFaultAndInterval() {
        let log1 = parser.parse(
            rawContent: """
            {"bug_type":"210","timestamp":"2026-03-10 14:20:00.00 +0700","os_version":"iPhone OS 18.3 (22D63)"}
            {"product":"iPhone14,2","date":"2026-03-10 14:20:00.00 +0700","panicString":"userspace watchdog timeout: thermalmonitord\\nMissing sensor(s): Prs0\\nTotal system uptime: 180 seconds"}
            """,
            fileName: "panic-full-1.ips"
        )
        let log2 = parser.parse(
            rawContent: """
            {"bug_type":"210","timestamp":"2026-03-10 14:23:10.00 +0700","os_version":"iPhone OS 18.3 (22D63)"}
            {"product":"iPhone14,2","date":"2026-03-10 14:23:10.00 +0700","panicString":"userspace watchdog timeout: thermalmonitord\\nMissing sensor(s): Prs0\\nTotal system uptime: 182 seconds"}
            """,
            fileName: "panic-full-2.ips"
        )

        let report = batchAnalyzer.analyze(logs: [log1, log2])
        XCTAssertEqual(report.panicCount, 2)
        XCTAssertEqual(report.recurringFaults.first?.code, "SENSOR_PRS0_CHARGING_FLEX")
        XCTAssertEqual(report.recurringFaults.first?.occurrences, 2)
        XCTAssertNotNil(report.averageIntervalMinutes)
        if let avg = report.averageIntervalMinutes {
            XCTAssertLessThan(avg, 4.0)
        }
    }

    func testDeviceModelMapper() {
        XCTAssertEqual(DeviceModelMapper.marketingName(for: "iPhone16,2"), "iPhone 15 Pro Max (iPhone16,2)")
        XCTAssertEqual(DeviceModelMapper.marketingName(for: "iPhone17,2"), "iPhone 16 Pro Max (iPhone17,2)")
        XCTAssertEqual(DeviceModelMapper.marketingName(for: nil), "Unknown iOS Device")
    }
}
