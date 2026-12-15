import Foundation
import SwiftUI

public enum LogKind: String, Codable, CaseIterable {
    case panicFull = "panic-full"
    case resetCounter = "ResetCounter"
    case panicBase = "panic-base"
    case unknown = "unknown"

    public func displayName(lang: AppLanguage) -> String {
        switch self {
        case .panicFull:
            return lang == .vietnamese ? "Panic Full (Lỗi Kernel / Phần cứng)" : "Panic Full (Kernel / Hardware Panic)"
        case .resetCounter:
            return lang == .vietnamese ? "Reset Counter (Bộ đếm khởi động lại)" : "Reset Counter (Unexpected Reset Log)"
        case .panicBase:
            return lang == .vietnamese ? "Panic Base (Nhật ký panic rút gọn)" : "Panic Base (Minimal Panic Log)"
        case .unknown:
            return lang == .vietnamese ? "Nhật ký khác / Chưa xác định" : "Other / Unknown Diagnostic Log"
        }
    }

    public var shortBadge: String {
        switch self {
        case .panicFull: return "PANIC FULL"
        case .resetCounter: return "RESET COUNTER"
        case .panicBase: return "PANIC BASE"
        case .unknown: return "LOG"
        }
    }
}

public enum DiagnosisSeverity: String, Codable, Comparable {
    case critical
    case high
    case medium
    case low
    case info

    private var rank: Int {
        switch self {
        case .critical: return 4
        case .high: return 3
        case .medium: return 2
        case .low: return 1
        case .info: return 0
        }
    }

    public static func < (lhs: DiagnosisSeverity, rhs: DiagnosisSeverity) -> Bool {
        return lhs.rank < rhs.rank
    }

    public func label(lang: AppLanguage) -> String {
        switch self {
        case .critical: return lang == .vietnamese ? "Nghiêm trọng" : "Critical"
        case .high: return lang == .vietnamese ? "Cao" : "High"
        case .medium: return lang == .vietnamese ? "Trung bình" : "Medium"
        case .low: return lang == .vietnamese ? "Thấp" : "Low"
        case .info: return lang == .vietnamese ? "Thông tin" : "Info"
        }
    }

    public var color: Color {
        switch self {
        case .critical: return Color(red: 0.88, green: 0.16, blue: 0.16)
        case .high: return Color(red: 0.92, green: 0.42, blue: 0.08)
        case .medium: return Color(red: 0.85, green: 0.62, blue: 0.05)
        case .low: return Color(red: 0.14, green: 0.56, blue: 0.85)
        case .info: return Color.secondary
        }
    }
}

public enum FaultCategory: String, Codable, CaseIterable {
    case chargingPortFlex
    case batteryPower
    case powerButtonFlex
    case earpieceProximityFlex
    case displayCoprocessor
    case nandStorage
    case basebandModem
    case wifiBluetooth
    case cameraISP
    case audioSystem
    case logicBoardIC
    case softwareOS
    case resetLoop

    public func label(lang: AppLanguage) -> String {
        switch self {
        case .chargingPortFlex:
            return lang == .vietnamese ? "Cáp sạc / Cảm biến áp suất" : "Charging Port Flex / Sensor"
        case .batteryPower:
            return lang == .vietnamese ? "Pin / Cảm biến nhiệt / Nguồn" : "Battery / Thermal / Power"
        case .powerButtonFlex:
            return lang == .vietnamese ? "Cáp nút nguồn / Mic sau / Flash" : "Power Button / Rear Mic Flex"
        case .earpieceProximityFlex:
            return lang == .vietnamese ? "Cụm loa trong / Cảm biến tiệm cận / Face ID" : "Earpiece / Proximity / Face ID Flex"
        case .displayCoprocessor:
            return lang == .vietnamese ? "Màn hình / Cáp màn hình (DCP)" : "Display / Screen Flex (DCP)"
        case .nandStorage:
            return lang == .vietnamese ? "Ổ cứng NAND / Bộ nhớ trong" : "NAND Flash / Storage"
        case .basebandModem:
            return lang == .vietnamese ? "IC Sóng (Baseband / Modem)" : "Baseband / Cellular Modem"
        case .wifiBluetooth:
            return lang == .vietnamese ? "IC Wi-Fi / Bluetooth" : "Wi-Fi / Bluetooth IC"
        case .cameraISP:
            return lang == .vietnamese ? "Camera / Cáp Camera (ISP)" : "Camera Module / ISP"
        case .audioSystem:
            return lang == .vietnamese ? "IC Âm thanh / Loa / Mic" : "Audio IC / Codec"
        case .logicBoardIC:
            return lang == .vietnamese ? "Mainboard / CPU / RAM / Bus I2C" : "Logic Board / SoC / I2C Bus"
        case .softwareOS:
            return lang == .vietnamese ? "Phần mềm iOS / Daemon treo" : "iOS Software / Daemon Hang"
        case .resetLoop:
            return lang == .vietnamese ? "Chu kỳ khởi động lại bất thường" : "Unexpected Reboot / Reset Loop"
        }
    }

    public var systemImage: String {
        switch self {
        case .chargingPortFlex: return "bolt.horizontal.circle.fill"
        case .batteryPower: return "battery.25"
        case .powerButtonFlex: return "power"
        case .earpieceProximityFlex: return "faceid"
        case .displayCoprocessor: return "iphone"
        case .nandStorage: return "internaldrive.fill"
        case .basebandModem: return "antenna.radiowaves.left.and.right"
        case .wifiBluetooth: return "wifi.exclamationmark"
        case .cameraISP: return "camera.fill"
        case .audioSystem: return "speaker.wave.2.fill"
        case .logicBoardIC: return "cpu"
        case .softwareOS: return "gearshape.2.fill"
        case .resetLoop: return "arrow.clockwise.circle.fill"
        }
    }
}

public struct LocalizedText: Codable, Equatable, Hashable {
    public let vi: String
    public let en: String

    public init(vi: String, en: String) {
        self.vi = vi
        self.en = en
    }

    public func value(_ lang: AppLanguage) -> String {
        return lang == .vietnamese ? vi : en
    }
}

public struct DiagnosisFinding: Identifiable, Codable, Equatable {
    public let id: String
    public let code: String
    public let title: LocalizedText
    public let summary: LocalizedText
    public let category: FaultCategory
    public let severity: DiagnosisSeverity
    public let confidence: Int
    public let suspectedParts: [LocalizedText]
    public let recommendedActions: [LocalizedText]
    public let matchedEvidence: [String]

    public init(
        id: String = UUID().uuidString,
        code: String,
        title: LocalizedText,
        summary: LocalizedText,
        category: FaultCategory,
        severity: DiagnosisSeverity,
        confidence: Int,
        suspectedParts: [LocalizedText],
        recommendedActions: [LocalizedText],
        matchedEvidence: [String]
    ) {
        self.id = id
        self.code = code
        self.title = title
        self.summary = summary
        self.category = category
        self.severity = severity
        self.confidence = max(1, min(100, confidence))
        self.suspectedParts = suspectedParts
        self.recommendedActions = recommendedActions
        self.matchedEvidence = matchedEvidence
    }
}

public struct ParsedDiagnosticLog: Identifiable, Codable, Equatable {
    public let id: UUID
    public let fileName: String
    public let kind: LogKind
    public let bugType: String?
    public let productIdentifier: String?
    public let deviceMarketingName: String
    public let osVersion: String?
    public let buildVersion: String?
    public let timestampString: String?
    public let parsedDate: Date?
    public let incidentID: String?
    public let socID: String?
    public let kernelVersion: String?
    public let uptimeSeconds: Int?
    public let missingSensors: [String]
    public let watchdogDaemon: String?
    public let resetCount: Int?
    public let resetReason: String?
    public let panicSummaryLine: String?
    public let panicString: String
    public let rawTextPreview: String
    public let findings: [DiagnosisFinding]
    public let analyzedAt: Date

    public init(
        id: UUID = UUID(),
        fileName: String,
        kind: LogKind,
        bugType: String?,
        productIdentifier: String?,
        deviceMarketingName: String,
        osVersion: String?,
        buildVersion: String?,
        timestampString: String?,
        parsedDate: Date?,
        incidentID: String?,
        socID: String?,
        kernelVersion: String?,
        uptimeSeconds: Int?,
        missingSensors: [String],
        watchdogDaemon: String?,
        resetCount: Int?,
        resetReason: String?,
        panicSummaryLine: String?,
        panicString: String,
        rawTextPreview: String,
        findings: [DiagnosisFinding],
        analyzedAt: Date = Date()
    ) {
        self.id = id
        self.fileName = fileName
        self.kind = kind
        self.bugType = bugType
        self.productIdentifier = productIdentifier
        self.deviceMarketingName = deviceMarketingName
        self.osVersion = osVersion
        self.buildVersion = buildVersion
        self.timestampString = timestampString
        self.parsedDate = parsedDate
        self.incidentID = incidentID
        self.socID = socID
        self.kernelVersion = kernelVersion
        self.uptimeSeconds = uptimeSeconds
        self.missingSensors = missingSensors
        self.watchdogDaemon = watchdogDaemon
        self.resetCount = resetCount
        self.resetReason = resetReason
        self.panicSummaryLine = panicSummaryLine
        self.panicString = panicString
        self.rawTextPreview = rawTextPreview
        self.findings = findings
        self.analyzedAt = analyzedAt
    }

    public var highestSeverity: DiagnosisSeverity {
        return findings.map { $0.severity }.max() ?? .info
    }

    public var primaryFinding: DiagnosisFinding? {
        return findings.first
    }

    public var isThreeMinuteRebootPattern: Bool {
        if let uptime = uptimeSeconds, uptime >= 150 && uptime <= 215 {
            return true
        }
        return false
    }
}

public struct RecurringFaultGroup: Identifiable, Equatable {
    public let id: String
    public let code: String
    public let title: LocalizedText
    public let category: FaultCategory
    public let severity: DiagnosisSeverity
    public let occurrences: Int
    public let totalLogs: Int
    public let boostedConfidence: Int
    public let suspectedParts: [LocalizedText]
}

public struct BatchDiagnosisReport: Identifiable, Equatable {
    public let id: UUID
    public let logs: [ParsedDiagnosticLog]
    public let panicCount: Int
    public let resetCounterCount: Int
    public let recurringFaults: [RecurringFaultGroup]
    public let averageIntervalMinutes: Double?
    public let overallConclusion: LocalizedText
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        logs: [ParsedDiagnosticLog],
        panicCount: Int,
        resetCounterCount: Int,
        recurringFaults: [RecurringFaultGroup],
        averageIntervalMinutes: Double?,
        overallConclusion: LocalizedText,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.logs = logs
        self.panicCount = panicCount
        self.resetCounterCount = resetCounterCount
        self.recurringFaults = recurringFaults
        self.averageIntervalMinutes = averageIntervalMinutes
        self.overallConclusion = overallConclusion
        self.createdAt = createdAt
    }
}
