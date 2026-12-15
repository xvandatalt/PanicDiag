import Foundation

public struct SampleLogItem: Identifiable {
    public let id: String
    public let fileName: String
    public let title: LocalizedText
    public let content: String
}

public enum SampleLogsProvider {
    public static let samples: [SampleLogItem] = [
        SampleLogItem(
            id: "sample_prs0",
            fileName: "panic-full-2026-03-10-142201.000.ips",
            title: LocalizedText(
                vi: "Mẫu 1: Panic Full — Mất Prs0 (Reboot 3 phút / Cáp sạc)",
                en: "Sample 1: Panic Full — Missing Prs0 (3-Min Reboot / Charging Flex)"
            ),
            content: """
            {"bug_type":"210","timestamp":"2026-03-10 14:22:01.00 +0700","os_version":"iPhone OS 18.3 (22D63)","incident_id":"A1B2C3D4-1111-4222-9333-000000000001"}
            {
              "build": "iPhone OS 18.3 (22D63)",
              "product": "iPhone14,2",
              "socId": "8110",
              "date": "2026-03-10 14:22:01.00 +0700",
              "incident": "A1B2C3D4-1111-4222-9333-000000000001",
              "kernel": "Darwin Kernel Version 24.3.0",
              "panicString": "panic(cpu 1 caller 0xfffffff01a234568): userspace watchdog timeout: no successful checkins from thermalmonitord (2 induced crashes)\\nservice: thermalmonitord, total successful checkins in 180 seconds: 0\\nMissing sensor(s): Prs0\\nTotal system uptime: 182 seconds"
            }
            """
        ),
        SampleLogItem(
            id: "sample_tg0b",
            fileName: "panic-full-2026-03-11-091533.000.ips",
            title: LocalizedText(
                vi: "Mẫu 2: Panic Full — Mất TG0B (Cảm biến nhiệt Pin)",
                en: "Sample 2: Panic Full — Missing TG0B (Battery Thermal Sensor)"
            ),
            content: """
            {"bug_type":"210","timestamp":"2026-03-11 09:15:33.00 +0700","os_version":"iPhone OS 17.6.1 (21G93)","incident_id":"B2C3D4E5-2222-4333-9444-000000000002"}
            {
              "build": "iPhone OS 17.6.1 (21G93)",
              "product": "iPhone12,1",
              "socId": "8030",
              "date": "2026-03-11 09:15:33.00 +0700",
              "panicString": "panic(cpu 0 caller 0xfffffff019881234): userspace watchdog timeout: no successful checkins from thermalmonitord\\nMissing sensor(s): TG0B\\nTotal system uptime: 184 seconds"
            }
            """
        ),
        SampleLogItem(
            id: "sample_ans2",
            fileName: "panic-full-2026-03-12-200412.000.ips",
            title: LocalizedText(
                vi: "Mẫu 3: Panic Full — Lỗi ổ cứng NAND (ANS2)",
                en: "Sample 3: Panic Full — NAND Storage Fault (ANS2)"
            ),
            content: """
            {"bug_type":"210","timestamp":"2026-03-12 20:04:12.00 +0700","os_version":"iPhone OS 16.7.2 (20H115)","incident_id":"C3D4E5F6-3333-4444-9555-000000000003"}
            {
              "build": "iPhone OS 16.7.2 (20H115)",
              "product": "iPhone13,4",
              "socId": "8101",
              "date": "2026-03-12 20:04:12.00 +0700",
              "panicString": "panic(cpu 2 caller 0xfffffff022114455): AppleANS2NVMeController::fatalError - ANS2 SART timeout waiting for NAND completion"
            }
            """
        ),
        SampleLogItem(
            id: "sample_reset",
            fileName: "ResetCounter-2026-03-13-081000.ips",
            title: LocalizedText(
                vi: "Mẫu 4: ResetCounter — Khởi động lại đột ngột do sụt áp Pin",
                en: "Sample 4: ResetCounter — Unexpected Battery Voltage Drop Reset"
            ),
            content: """
            {"bug_type":"115","timestamp":"2026-03-13 08:10:00.00 +0700","os_version":"iPhone OS 15.8.3 (19H386)","incident_id":"D4E5F6A7-4444-4555-9666-000000000004"}
            {
              "bug_type": "115",
              "product": "iPhone10,3",
              "date": "2026-03-13 08:10:00.00 +0700",
              "reset_count": 6,
              "reason": "Unexpected battery undervoltage brownout reset"
            }
            """
        )
    ]
}

public enum ReportExporter {
    public static func formatReport(for log: ParsedDiagnosticLog, lang: AppLanguage) -> String {
        var lines: [String] = []
        lines.append("=== PanicDiag Diagnostic Report ===")
        lines.append("\(lang == .vietnamese ? "Tệp" : "File"): \(log.fileName)")
        lines.append("\(lang == .vietnamese ? "Loại log" : "Log Type"): \(log.kind.displayName(lang: lang))")
        lines.append("\(lang == .vietnamese ? "Thiết bị" : "Device"): \(log.deviceMarketingName)")
        if let os = log.osVersion {
            lines.append("iOS: \(os)")
        }
        if let ts = log.timestampString {
            lines.append("\(lang == .vietnamese ? "Thời gian" : "Timestamp"): \(ts)")
        }
        if let uptime = log.uptimeSeconds {
            lines.append("Uptime: \(uptime)s")
        }
        if !log.missingSensors.isEmpty {
            lines.append("Missing Sensor(s): \(log.missingSensors.joined(separator: ", "))")
        }
        if let rc = log.resetCount {
            lines.append("Reset Count: \(rc)")
        }
        lines.append("")
        lines.append(lang == .vietnamese ? "--- KẾT QUẢ CHẨN ĐOÁN ---" : "--- DIAGNOSIS FINDINGS ---")
        for (idx, f) in log.findings.enumerated() {
            lines.append("\(idx + 1). [\(f.severity.label(lang: lang).uppercased()) | \(f.confidence)%] \(f.title.value(lang))")
            lines.append("   \(f.summary.value(lang))")
            if !f.suspectedParts.isEmpty {
                let parts = f.suspectedParts.map { $0.value(lang) }.joined(separator: "; ")
                lines.append("   \(lang == .vietnamese ? "Linh kiện nghi ngờ" : "Suspected parts"): \(parts)")
            }
            if !f.matchedEvidence.isEmpty {
                lines.append("   \(lang == .vietnamese ? "Bằng chứng" : "Evidence"): \(f.matchedEvidence.joined(separator: ", "))")
            }
        }
        if let summary = log.panicSummaryLine, !summary.isEmpty {
            lines.append("")
            lines.append("Panic Header: \(summary)")
        }
        return lines.joined(separator: "\n")
    }
}
