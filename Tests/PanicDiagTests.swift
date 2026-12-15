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

    func testRealWorldTG0BLogHasNoFalsePositivesFromProcessByPidOrHealthyServices() {
        let realLog = """
        {"bug_type":"210","timestamp":"2026-11-28 11:20:34.00 +0700","os_version":"iPhone OS 15.8.3 (19H386)","incident_id":"C65674CB-DABA-465B-90E3-01C3A4F71A92"}
        {
          "build" : "iPhone OS 15.8.3 (19H386)",
          "product" : "iPhone9,2",
          "socId" : "0x00008010",
          "date" : "2026-11-28 11:20:34.58 +0700",
          "panicString" : "panic(cpu 1 caller 0xfffffff02072bf58): userspace watchdog timeout: no successful checkins from thermalmonitord since load\\nservice returned not alive with context : is_alive_func returned unhealthy : current ffffffe, mask 1ffffff, expected 1ffffff. EC: 1 EH: 3758097110 3758097110 SD: 0 BC: 0 RC: -1 BS: 0, Missing sensor(s): TG0B \\nservice: backboardd, total successful checkins since load (180 seconds ago): 19, last successful checkin: 0 seconds ago\\nservice: SpringBoard, total successful checkins since load (179 seconds ago): 18, last successful checkin: 0 seconds ago\\nservice: mediaserverd, total successful checkins since load (180 seconds ago): 19, last successful checkin: 0 seconds ago\\nservice: thermalmonitord, no successful checkins since load (180 seconds ago)\\nservice: wifid, total successful checkins since load (180 seconds ago): 19, last \\nDebugger message: panic\\nEpoch Time:        sec       usec\\n  Boot    : 0x6b0a55a8 0x000c8c36\\n  Calendar: 0x6b0a566e 0x000e924e\\nThread task pri cpu_usage\\n0xffffffe4e5b9c708 watchdogd 97 0\\n0xffffffe4e5aaf138 backboardd 63 99\\nPanicked task 0xffffffe40012ebf8: 215 pages, 3 threads: pid 57: watchdogd\\n",
          "processByPid" : {
            "0" : {
              "procname": "kernel_task",
              "threadById": {
                "687": {"name": "AppleBasebandPCITraceBackendRaw"},
                "882": {"name": "AppleSPU"},
                "649": {"name": "AppleBCMWLANBusInterfacePCIe"},
                "499": {"name": "AppleCS42L71Audio"},
                "409": {"name": "AppleD2333PMU"},
                "505": {"name": "AppleEmbeddedNVMeController"},
                "108": {"schedFlags": ["TH_SFLAG_UNKNOWN_0x80000"]}
              }
            }
          }
        }
        """

        let log = parser.parse(rawContent: realLog, fileName: "panic-full-2026-11-28-112034.000.ips")

        XCTAssertEqual(log.deviceMarketingName, "iPhone 7 Plus (iPhone9,2)")
        XCTAssertEqual(log.uptimeSeconds, 180)
        XCTAssertTrue(log.isThreeMinuteRebootPattern)
        XCTAssertEqual(log.watchdogDaemon, "thermalmonitord")
        XCTAssertEqual(log.missingSensors, ["TG0B"])
        XCTAssertEqual(log.findings.count, 1, "Should ONLY report TG0B battery sensor with zero false positives, got: \(log.findings.map { $0.code })")
        XCTAssertEqual(log.findings.first?.code, "SENSOR_TG0B_BATTERY")
    }
}
