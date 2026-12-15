import Foundation

public struct KnownSignatureReference: Identifiable, Equatable {
    public let id: String
    public let keyword: String
    public let category: FaultCategory
    public let severity: DiagnosisSeverity
    public let title: LocalizedText
    public let description: LocalizedText
    public let suspectedParts: [LocalizedText]
}

public struct PanicDiagnosisEngine {
    private struct Rule {
        let code: String
        let patterns: [String]
        let title: LocalizedText
        let summary: LocalizedText
        let category: FaultCategory
        let severity: DiagnosisSeverity
        let baseConfidence: Int
        let suspectedParts: [LocalizedText]
        let recommendedActions: [LocalizedText]
    }

    public init() {}

    public func diagnose(log: ParsedDiagnosticLog) -> [DiagnosisFinding] {
        var findings: [DiagnosisFinding] = []
        let corpus = buildSearchCorpus(from: log)

        if log.kind == .resetCounter {
            findings.append(contentsOf: diagnoseResetCounter(log: log, corpus: corpus))
        }

        // 1. Evaluate Missing Sensor & 3-Minute Reboot patterns first (highest practical value)
        findings.append(contentsOf: diagnoseMissingSensors(log: log, corpus: corpus))

        let hasMissingSensorFinding = findings.contains(where: { $0.code.hasPrefix("SENSOR_") })

        // 2. Evaluate comprehensive rule catalog against the filtered panic-cause corpus only
        for rule in Self.rules {
            // Do not emit generic userspace watchdog OS hang when a specific hardware sensor fault is already identified
            if rule.code == "USERSPACE_WATCHDOG_OS" {
                if hasMissingSensorFinding || (log.watchdogDaemon?.lowercased().contains("thermalmonitord") == true) {
                    continue
                }
            }

            let matches = matchedTokens(for: rule.patterns, in: corpus)
            if !matches.isEmpty {
                var confidence = rule.baseConfidence
                if matches.count >= 2 {
                    confidence = min(98, confidence + 6)
                }
                if log.isThreeMinuteRebootPattern && rule.category == .chargingPortFlex {
                    confidence = min(98, confidence + 5)
                }
                if !findings.contains(where: { $0.code == rule.code }) {
                    findings.append(
                        DiagnosisFinding(
                            code: rule.code,
                            title: rule.title,
                            summary: rule.summary,
                            category: rule.category,
                            severity: rule.severity,
                            confidence: confidence,
                            suspectedParts: rule.suspectedParts,
                            recommendedActions: rule.recommendedActions,
                            matchedEvidence: matches
                        )
                    )
                }
            }
        }

        // 3. Special check: 3-minute reboot with thermalmonitord even if sensor name wasn't matched
        if log.isThreeMinuteRebootPattern || (log.watchdogDaemon?.lowercased().contains("thermalmonitord") == true) {
            if !findings.contains(where: { $0.code.hasPrefix("SENSOR_") || $0.code == "THERMAL_3MIN_REBOOT" }) {
                findings.append(
                    DiagnosisFinding(
                        code: "THERMAL_3MIN_REBOOT",
                        title: LocalizedText(
                            vi: "Lỗi khởi động lại mỗi 3 phút (thermalmonitord)",
                            en: "3-Minute Reboot Pattern (thermalmonitord Timeout)"
                        ),
                        summary: LocalizedText(
                            vi: "Hệ thống không nhận được phản hồi từ cảm biến nhiệt độ/áp suất sau ~180 giây nên tự động ép khởi động lại để bảo vệ máy.",
                            en: "thermalmonitord did not receive required sensor check-ins (~180s), forcing a protective system reboot."
                        ),
                        category: .chargingPortFlex,
                        severity: .critical,
                        confidence: 88,
                        suspectedParts: [
                            LocalizedText(vi: "Cáp sạc (Charging Port Flex)", en: "Charging Port Flex"),
                            LocalizedText(vi: "Pin / Chân kết nối Pin (Battery Connector)", en: "Battery / Battery Connector"),
                            LocalizedText(vi: "Cáp nút nguồn / Cáp loa trong", en: "Power Button Flex / Earpiece Flex")
                        ],
                        recommendedActions: [
                            LocalizedText(vi: "Thử thay cáp sạc zin trước vì đây là nguyên nhân phổ biến nhất (>70%).", en: "Test with a known-good OEM charging port flex first (>70% of cases)."),
                            LocalizedText(vi: "Kiểm tra chân pin, cảm biến nhiệt pin và cáp nút nguồn nếu thay cáp sạc chưa hết.", en: "Inspect battery connector, battery thermistor, and power flex if issue persists.")
                        ],
                        matchedEvidence: [
                            log.watchdogDaemon ?? "thermalmonitord",
                            log.uptimeSeconds.map { "Uptime: \($0)s" } ?? "Watchdog timeout"
                        ]
                    )
                )
            }
        }

        // 4. Fallback if no specific rule matched
        if findings.isEmpty {
            if log.kind == .panicFull || log.kind == .panicBase {
                findings.append(
                    DiagnosisFinding(
                        code: "GENERIC_KERNEL_PANIC",
                        title: LocalizedText(
                            vi: "Kernel Panic chưa khớp chữ ký phần cứng cụ thể",
                            en: "Unclassified Kernel Panic"
                        ),
                        summary: LocalizedText(
                            vi: "Đã phát hiện file Panic nhưng chưa thấy mã cảm biến hoặc IC phần cứng đặc trưng. Có thể do lỗi tạm thời của iOS hoặc lỗi sâu trên mainboard.",
                            en: "Kernel panic detected without a specific known sensor or IC token. Could be a transient iOS bug or deeper logic board fault."
                        ),
                        category: .softwareOS,
                        severity: .medium,
                        confidence: 45,
                        suspectedParts: [
                            LocalizedText(vi: "Hệ điều hành iOS / Bộ nhớ tạm", en: "iOS Software / OS Corruption"),
                            LocalizedText(vi: "Kiểm tra thêm các file panic-full khác để tìm mẫu lặp lại", en: "Compare multiple panic-full logs for recurring patterns")
                        ],
                        recommendedActions: [
                            LocalizedText(vi: "Nếu chỉ xuất hiện 1 lần duy nhất, hãy theo dõi thêm và cập nhật iOS mới nhất.", en: "If this occurred only once, monitor the device and update to the latest iOS."),
                            LocalizedText(vi: "Chọn nhiều file panic-full cùng lúc trong app để kiểm tra xem lỗi có lặp lại không.", en: "Import multiple panic-full files together to check for recurring patterns.")
                        ],
                        matchedEvidence: log.panicSummaryLine.map { [$0] } ?? ["bug_type: \(log.bugType ?? "unknown")"]
                    )
                )
            } else {
                findings.append(
                    DiagnosisFinding(
                        code: "UNRECOGNIZED_LOG",
                        title: LocalizedText(
                            vi: "Không phải file Panic Full hoặc Reset Counter chuẩn",
                            en: "Not a Standard Panic Full or Reset Counter Log"
                        ),
                        summary: LocalizedText(
                            vi: "File này có thể là nhật ký ứng dụng thông thường hoặc bị cắt bớt nội dung. Hãy chọn file có tên bắt đầu bằng 'panic-full-' hoặc 'ResetCounter-'.",
                            en: "This file appears to be a regular app/analytics log or truncated. Please pick files starting with 'panic-full-' or 'ResetCounter-'."
                        ),
                        category: .softwareOS,
                        severity: .info,
                        confidence: 40,
                        suspectedParts: [],
                        recommendedActions: [
                            LocalizedText(vi: "Vào Cài đặt → Quyền riêng tư & Bảo mật → Phân tích & Cải tiến → Dữ liệu phân tích để tìm file panic-full hoặc ResetCounter.", en: "Go to Settings → Privacy & Security → Analytics & Improvements → Analytics Data and export panic-full or ResetCounter files.")
                        ],
                        matchedEvidence: [log.fileName]
                    )
                )
            }
        }

        return findings.sorted { lhs, rhs in
            if lhs.severity != rhs.severity {
                return lhs.severity > rhs.severity
            }
            return lhs.confidence > rhs.confidence
        }
    }

    // MARK: - ResetCounter Diagnosis

    private func diagnoseResetCounter(log: ParsedDiagnosticLog, corpus: String) -> [DiagnosisFinding] {
        var result: [DiagnosisFinding] = []
        let lower = corpus.lowercased()
        let count = log.resetCount ?? 1

        var severity: DiagnosisSeverity = .medium
        var confidence = 72
        var parts: [LocalizedText] = [
            LocalizedText(vi: "Pin (sụt áp đột ngột / chai pin)", en: "Battery (sudden voltage drop / degraded cell)"),
            LocalizedText(vi: "IC nguồn (PMIC) hoặc đường cấp nguồn chính", en: "PMIC / Main power rail"),
            LocalizedText(vi: "Xung đột phần mềm iOS / Watchdog reset", en: "iOS software crash / Watchdog reset")
        ]
        var actions: [LocalizedText] = [
            LocalizedText(vi: "Kiểm tra xem trong Dữ liệu phân tích có file 'panic-full' trùng thời điểm không để xác định chính xác linh kiện hỏng.", en: "Check Analytics Data for 'panic-full' logs around the same timestamp to pinpoint faulty hardware."),
            LocalizedText(vi: "Kiểm tra tình trạng Pin (Battery Health) và thử sạc/dùng ở mức pin dưới 30% xem máy có tự sập không.", en: "Check Battery Health and test whether sudden shutdowns occur under load or below 30% charge.")
        ]

        var evidence: [String] = ["bug_type: 115 (ResetCounter)"]
        if let rc = log.resetCount {
            evidence.append("Reset Count: \(rc)")
        }
        if let reason = log.resetReason, !reason.isEmpty {
            evidence.append("Reason: \(reason)")
        }

        if count >= 5 {
            severity = .high
            confidence = 85
        } else if count >= 2 {
            severity = .medium
            confidence = 78
        } else {
            severity = .low
            confidence = 68
        }

        if lower.contains("thermal") || lower.contains("overtemp") {
            severity = .high
            confidence = 86
            parts.insert(LocalizedText(vi: "Cảm biến nhiệt / Quá nhiệt phần cứng", en: "Thermal sensor / Hardware overheating"), at: 0)
            evidence.append("Thermal reset detected")
        } else if lower.contains("battery") || lower.contains("vbat") || lower.contains("undervoltage") || lower.contains("brownout") {
            severity = .high
            confidence = 88
            parts = [
                LocalizedText(vi: "Pin iPhone/iPad (sụt áp / chai pin / lỗi mạch bảo vệ)", en: "Battery (voltage sag / degraded cells / BMS fault)"),
                LocalizedText(vi: "Chân pin hoặc IC sạc / PMIC", en: "Battery connector or Charging IC / PMIC")
            ]
            actions.insert(LocalizedText(vi: "Ưu tiên kiểm tra và thay Pin mới để loại trừ lỗi sụt áp.", en: "Prioritize testing/replacing the battery to rule out voltage sag."), at: 0)
            evidence.append("Power/Battery brownout indicator")
        }

        result.append(
            DiagnosisFinding(
                code: "RESET_COUNTER_EVENT",
                title: LocalizedText(
                    vi: count > 1 ? "Máy khởi động lại bất thường (\(count) lần ghi nhận)" : "Phát hiện sự kiện Reset Counter (Khởi động lại đột ngột)",
                    en: count > 1 ? "Repeated Unexpected Resets (\(count) recorded)" : "Unexpected Reset Detected (ResetCounter)"
                ),
                summary: LocalizedText(
                    vi: "File ResetCounter ghi nhận máy đã tự khởi động lại ngoài ý muốn (sập nguồn, tụt áp pin, quá nhiệt hoặc watchdog reset). Nên chọn nhiều file ResetCounter cùng lúc để xem tần suất lặp lại.",
                    en: "ResetCounter indicates an unexpected reboot (sudden power loss, battery drop, thermal shutdown, or watchdog reset). Import multiple ResetCounter files to measure frequency."
                ),
                category: .resetLoop,
                severity: severity,
                confidence: confidence,
                suspectedParts: parts,
                recommendedActions: actions,
                matchedEvidence: evidence
            )
        )
        return result
    }

    // MARK: - Missing Sensor Diagnosis

    private func diagnoseMissingSensors(log: ParsedDiagnosticLog, corpus: String) -> [DiagnosisFinding] {
        var result: [DiagnosisFinding] = []
        let sensorTokens = Set(log.missingSensors.map { $0.lowercased() })
        let lowerCorpus = corpus.lowercased()

        func hasSensorToken(_ candidates: [String]) -> Bool {
            for c in candidates {
                let lc = c.lowercased()
                if sensorTokens.contains(lc) {
                    return true
                }
                // Only fall back to corpus search if the token is a named sensor (not a short hex prefix)
                // or appears right after "missing sensor"
                if !lc.hasPrefix("0x") && lowerCorpus.contains(lc) {
                    return true
                }
            }
            return false
        }

        // Prs0 / Barometer / 0x800 -> Charging Port Flex
        if hasSensorToken(["prs0", "0x800", "barometer"]) {
            result.append(
                DiagnosisFinding(
                    code: "SENSOR_PRS0_CHARGING_FLEX",
                    title: LocalizedText(
                        vi: "Mất cảm biến áp suất Prs0 (Cáp sạc)",
                        en: "Missing Barometer Sensor Prs0 (Charging Port Flex)"
                    ),
                    summary: LocalizedText(
                        vi: "Cảm biến áp suất khí quyển (Prs0 / 0x800) nằm trực tiếp trên cụm cáp sạc bị mất kết nối, khiến iPhone tự khởi động lại sau mỗi 3 phút.",
                        en: "Barometer sensor (Prs0 / 0x800) located on the charging port flex failed to respond, triggering a classic 3-minute reboot loop."
                    ),
                    category: .chargingPortFlex,
                    severity: .critical,
                    confidence: log.isThreeMinuteRebootPattern ? 96 : 92,
                    suspectedParts: [
                        LocalizedText(vi: "Cáp sạc (Charging Port / Lightning / USB-C Flex)", en: "Charging Port Flex (Lightning / USB-C)"),
                        LocalizedText(vi: "Chân socket cáp sạc trên mainboard (nếu thay cáp vẫn lỗi)", en: "Charging flex FPC connector / I2C line on logic board")
                    ],
                    recommendedActions: [
                        LocalizedText(vi: "Thử thay cụm cáp sạc zin bóc máy (tránh cáp lô không có chip áp suất).", en: "Test with an OEM/original pull charging port flex (aftermarket flexes often lack the barometer IC)."),
                        LocalizedText(vi: "Vệ sinh và kiểm tra kính hiển vi chân socket cáp sạc xem có gãy/oxy hóa do vào nước không.", en: "Inspect the charging flex FPC connector for liquid damage or bent pins.")
                    ],
                    matchedEvidence: matchedTokens(for: ["Prs0", "0x800", "barometer", "Missing sensor"], in: corpus)
                )
            )
        }

        // mic1 -> Charging Port Flex
        if hasSensorToken(["mic1", "0x40000"]) {
            result.append(
                DiagnosisFinding(
                    code: "SENSOR_MIC1_CHARGING_FLEX",
                    title: LocalizedText(
                        vi: "Mất cảm biến Mic1 / 0x40000 (Cáp sạc dưới)",
                        en: "Missing Sensor mic1 / 0x40000 (Charging Port Flex)"
                    ),
                    summary: LocalizedText(
                        vi: "Hệ thống không giao tiếp được với cảm biến nhiệt/micro dưới (mic1 / 0x40000) trên cáp sạc, thường gây sập nguồn khởi động lại sau 3 phút.",
                        en: "Thermal/microphone sensor (mic1 / 0x40000) on the lower charging port assembly is unresponsive, causing 3-minute reboots."
                    ),
                    category: .chargingPortFlex,
                    severity: .critical,
                    confidence: 94,
                    suspectedParts: [
                        LocalizedText(vi: "Cáp sạc (Charging Port Flex)", en: "Charging Port Flex"),
                        LocalizedText(vi: "Đường mạch cảm biến trên mainboard", en: "Sensor I2C line on logic board")
                    ],
                    recommendedActions: [
                        LocalizedText(vi: "Thay cụm cáp sạc zin để kiểm tra (lỗi rất phổ biến sau khi máy rơi nước hoặc thay cáp lô).", en: "Replace with an OEM charging port flex (very common after liquid ingress or aftermarket part swap).")
                    ],
                    matchedEvidence: matchedTokens(for: ["mic1", "0x40000", "Missing sensor"], in: corpus)
                )
            )
        }

        // mic2 -> Power Button / Flash / Rear Mic Flex
        if hasSensorToken(["mic2", "0x20000", "0x100000"]) {
            result.append(
                DiagnosisFinding(
                    code: "SENSOR_MIC2_POWER_FLEX",
                    title: LocalizedText(
                        vi: "Mất cảm biến Mic2 (Cáp nút nguồn / Mic sau / Đèn Flash)",
                        en: "Missing Sensor mic2 (Power Button / Rear Mic / Flash Flex)"
                    ),
                    summary: LocalizedText(
                        vi: "Cảm biến nhiệt tích hợp trên cụm cáp nút nguồn / micro sau / đèn flash (mic2) bị mất tín hiệu, dẫn đến reboot 3 phút.",
                        en: "Thermal sensor integrated on the power button / rear mic / flash flex (mic2) is missing, causing a 3-minute reboot."
                    ),
                    category: .powerButtonFlex,
                    severity: .critical,
                    confidence: 92,
                    suspectedParts: [
                        LocalizedText(vi: "Cáp nút nguồn kèm Mic sau & Đèn Flash (Power/Flash Flex)", en: "Power Button / Rear Mic / Flash Flex"),
                        LocalizedText(vi: "Cụm sạc không dây (trên một số đời iPhone 12/13/14)", en: "Wireless charging coil flex (on select iPhone 12/13/14 models)")
                    ],
                    recommendedActions: [
                        LocalizedText(vi: "Thử thay cáp nút nguồn / cụm flash zin (kiểm tra xem cáp có bị rách khi tháo vỏ/kính lưng không).", en: "Test with a known-good OEM power/flash flex (often torn during back glass or housing repairs).")
                    ],
                    matchedEvidence: matchedTokens(for: ["mic2", "0x20000", "0x100000", "Missing sensor"], in: corpus)
                )
            )
        }

        // TG0B / TG0V -> Battery Thermistor / Battery / Charging Port
        if hasSensorToken(["tg0b", "tg0v"]) {
            result.append(
                DiagnosisFinding(
                    code: "SENSOR_TG0B_BATTERY",
                    title: LocalizedText(
                        vi: "Mất cảm biến nhiệt Pin (TG0B / TG0V)",
                        en: "Missing Battery Thermal Sensor (TG0B / TG0V)"
                    ),
                    summary: LocalizedText(
                        vi: "Mainboard không đọc được nhiệt độ hoặc điện áp từ cảm biến Pin (TG0B / TG0V). Thường gặp khi Pin lỗi mạch, chân pin hở/mất trở, hoặc cáp sạc lỗi đường SWI.",
                        en: "Logic board cannot read battery temperature/voltage sensor (TG0B / TG0V). Typically caused by a bad battery, damaged battery connector/SWI data line, or charging flex."
                    ),
                    category: .batteryPower,
                    severity: .critical,
                    confidence: log.isThreeMinuteRebootPattern ? 96 : 93,
                    suspectedParts: [
                        LocalizedText(vi: "Pin (Battery) — ưu tiên kiểm tra đầu tiên", en: "Battery — inspect/swap first"),
                        LocalizedText(vi: "Chân socket Pin & đường dữ liệu SWI / Gas Gauge trên mainboard", en: "Battery FPC connector & SWI / Gas Gauge line on board"),
                        LocalizedText(vi: "Cáp sạc (nếu lỗi đi kèm Prs0/mic1)", en: "Charging Port Flex (if paired with Prs0/mic1)")
                    ],
                    recommendedActions: [
                        LocalizedText(vi: "Thay thử viên Pin zin khác (đặc biệt nếu máy vừa thay pin hoặc báo 1% rồi sập).", en: "Test with a known-good OEM battery (especially if battery shows 1% or was recently replaced)."),
                        LocalizedText(vi: "Đo tổng trở chân giữa của socket Pin (đường SWI/NTC) trên mainboard.", en: "Check diode-mode readings on the battery connector data/SWI pins.")
                    ],
                    matchedEvidence: matchedTokens(for: ["TG0B", "TG0V", "Missing sensor"], in: corpus)
                )
            )
        }

        // ALS / Prox / 0x400000 / 0x800000 -> Earpiece / Proximity / Face ID Flex
        if hasSensorToken(["als", "prox", "0x400000", "0x800000"]) && lowerCorpus.contains("missing sensor") {
            result.append(
                DiagnosisFinding(
                    code: "SENSOR_PROX_EARPIECE_FLEX",
                    title: LocalizedText(
                        vi: "Mất cảm biến tiệm cận / Ánh sáng (Cụm loa trong)",
                        en: "Missing Proximity / Ambient Light Sensor (Earpiece Flex)"
                    ),
                    summary: LocalizedText(
                        vi: "Cảm biến tiệm cận (Prox) hoặc ánh sáng (ALS) gắn trên cụm cáp loa trong / Face ID bị chập hoặc đứt mạch, thường do vào nước qua màng loa trên.",
                        en: "Proximity (Prox) or Ambient Light Sensor (ALS) on the earpiece/Face ID flex is shorted or disconnected, often due to liquid entry through the top speaker mesh."
                    ),
                    category: .earpieceProximityFlex,
                    severity: .high,
                    confidence: 90,
                    suspectedParts: [
                        LocalizedText(vi: "Cụm cáp loa trong / Cảm biến tiệm cận (Earpiece / Prox Flex)", en: "Earpiece / Proximity / Flood Illuminator Flex"),
                        LocalizedText(vi: "Đường I2C cảm biến trên mainboard", en: "Sensor I2C bus on logic board")
                    ],
                    recommendedActions: [
                        LocalizedText(vi: "Rút thử cáp cụm loa trong ra và bật máy xem có hết tự khởi động lại không (lưu ý: tháo cụm này sẽ tạm mất Face ID khi test).", en: "Disconnect the earpiece/proximity flex to test if reboots stop (note: Face ID is temporarily disabled during this test).")
                    ],
                    matchedEvidence: matchedTokens(for: ["ALS", "Prox", "0x400000", "0x800000"], in: corpus)
                )
            )
        }

        return result
    }

    // MARK: - Helpers

    /// Builds a clean diagnostic corpus containing ONLY the actual panic cause / reset reason,
    /// stripping out healthy watchdog check-in lines, kernel thread lists (`processByPid`),
    /// memory zone dumps, and stackshot boilerplate that otherwise cause false positives.
    private func buildSearchCorpus(from log: ParsedDiagnosticLog) -> String {
        if log.kind == .resetCounter {
            return [
                log.resetReason ?? "",
                log.panicString,
                log.rawTextPreview
            ].joined(separator: "\n")
        }

        let sourceText: String
        if !log.panicString.isEmpty {
            sourceText = extractPanicCauseSection(from: log.panicString)
        } else {
            sourceText = extractPanicCauseSection(from: log.rawTextPreview)
        }

        return [
            sourceText,
            log.watchdogDaemon.map { "watchdog_culprit: \($0)" } ?? "",
            log.missingSensors.isEmpty ? "" : "Missing sensor(s): \(log.missingSensors.joined(separator: " "))"
        ].joined(separator: "\n")
    }

    private func extractPanicCauseSection(from panicString: String) -> String {
        let lines = panicString.components(separatedBy: .newlines)
        var kept: [String] = []
        var stopAtFooter = false

        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()

            // Stop once we hit the standard diagnostic metadata / zone / thread dump footer
            if lower.hasPrefix("debugger message:")
                || lower.hasPrefix("zone info:")
                || lower.hasPrefix("compressor info:")
                || lower.hasPrefix("thread task pri")
                || lower.hasPrefix("epoch time:")
                || lower.hasPrefix("\"processbypid\"")
                || lower.hasPrefix("\"memorystatus\"") {
                stopAtFooter = true
                continue
            }

            if stopAtFooter {
                // Still keep explicit RTKit / SMC / AOP / DCP panic lines if they appear later
                if lower.contains("panic(")
                    || lower.contains("missing sensor")
                    || lower.contains("smc panic")
                    || lower.contains("aop panic")
                    || lower.contains("dcp panic") {
                    kept.append(trimmed)
                }
                continue
            }

            // Skip healthy userspace watchdog service check-in lines
            // e.g. "service: mediaserverd, total successful checkins since load (180 seconds ago): 19, last successful checkin: 0 seconds ago"
            if lower.hasPrefix("service:")
                && lower.contains("total successful checkins")
                && !lower.contains("no successful checkins")
                && !lower.contains("not alive")
                && !lower.contains("unhealthy") {
                continue
            }

            if !trimmed.isEmpty {
                kept.append(trimmed)
            }
        }

        return kept.joined(separator: "\n")
    }

    private func matchedTokens(for patterns: [String], in corpus: String) -> [String] {
        let lowerCorpus = corpus.lowercased()
        var hits: [String] = []
        for pattern in patterns {
            if lowerCorpus.contains(pattern.lowercased()) {
                hits.append(pattern)
            }
        }
        return hits
    }

    // MARK: - Comprehensive Rule Table

    private static let rules: [Rule] = [
        // NAND / Storage
        Rule(
            code: "NAND_ANS2_STORAGE",
            patterns: ["ANS2", "SART", "IOFlashStorage", "nvme", "AppleANS2", "apfs_vfsop", "NAND"],
            title: LocalizedText(
                vi: "Lỗi ổ cứng NAND / Bộ điều khiển lưu trữ (ANS2)",
                en: "NAND Flash / Storage Controller Fault (ANS2)"
            ),
            summary: LocalizedText(
                vi: "Hệ thống báo lỗi đọc/ghi bộ nhớ trong NAND hoặc bộ điều khiển ANS2/NVMe. Thường do ổ cứng NAND xuống cấp, bong chân sau va đập, hoặc bộ nhớ đầy gây lỗi hệ thống tệp APFS.",
                en: "Kernel reported a failure in NAND storage or the ANS2/NVMe controller. Common causes include failing NAND, cracked solder joints after impact, or severe APFS corruption."
            ),
            category: .nandStorage,
            severity: .critical,
            baseConfidence: 88,
            suspectedParts: [
                LocalizedText(vi: "Ổ cứng NAND Flash trên mainboard", en: "NAND Flash IC on logic board"),
                LocalizedText(vi: "Nguồn cấp cho NAND (PP_VDD_MAIN / NAND Rails)", en: "NAND power rails / decoupling capacitors")
            ],
            recommendedActions: [
                LocalizedText(vi: "Sao lưu dữ liệu quan trọng NGAY LẬP TỨC vì máy có nguy cơ treo táo vĩnh viễn.", en: "Back up important data IMMEDIATELY—risk of permanent bootloop or data loss."),
                LocalizedText(vi: "Thử Restore sạch qua iTunes/Finder (DFU). Nếu báo lỗi 9 / 4013 / 4014 thì cần kiểm tra/thay NAND.", en: "Try a clean DFU restore. Errors 9 / 4013 / 4014 confirm hardware NAND repair is needed.")
            ]
        ),

        // SMC Panic
        Rule(
            code: "SMC_PANIC_POWER",
            patterns: ["SMC PANIC", "AppleSMC", "smc_panic", "SMC assertion"],
            title: LocalizedText(
                vi: "Lỗi SMC Panic (Quản lý nguồn / Sạc / Pin)",
                en: "SMC Panic (System Management / Power & Charging)"
            ),
            summary: LocalizedText(
                vi: "Bộ điều khiển quản lý hệ thống (SMC) gặp lỗi nghiêm trọng khi giao tiếp với IC sạc, Pin hoặc đường cấp nguồn chính.",
                en: "System Management Controller (SMC) hit a fatal assertion communicating with charging IC, battery, or power rails."
            ),
            category: .batteryPower,
            severity: .critical,
            baseConfidence: 86,
            suspectedParts: [
                LocalizedText(vi: "Pin / Cáp sạc / IC sạc (Hydra / Tristar / Tigris)", en: "Battery / Charging Port Flex / Charging IC (Hydra / Tristar / Tigris)"),
                LocalizedText(vi: "Đường giao tiếp I2C / PMIC trên mainboard", en: "I2C bus / PMIC on logic board")
            ],
            recommendedActions: [
                LocalizedText(vi: "Thử rút cáp sạc, thay thử pin zin và kiểm tra dòng sạc bằng đồng hồ đo dòng USB.", en: "Test with a known-good battery/charging flex and measure USB charging current draw."),
                LocalizedText(vi: "Kiểm tra chạm chập trên đường I2C hoặc IC sạc (Hydra/Tristar).", en: "Check for I2C bus shorts or faulty charging IC.")
            ]
        ),

        // AOP Panic
        Rule(
            code: "AOP_PANIC_COPROCESSOR",
            patterns: ["AOP PANIC", "AppleSPU", "RTKit: aop", "aop-panic"],
            title: LocalizedText(
                vi: "Lỗi AOP Panic (Bộ đồng xử lý cảm biến Always-On)",
                en: "AOP Panic (Always-On Processor / Sensor Hub)"
            ),
            summary: LocalizedText(
                vi: "Bộ đồng xử lý luôn bật (AOP) quản lý các cảm biến, âm thanh nền, Face ID và cụm cáp ngoài bị treo hoặc lỗi phản hồi.",
                en: "Always-On Processor (AOP) managing motion/audio/proximity sensors crashed or timed out."
            ),
            category: .earpieceProximityFlex,
            severity: .high,
            baseConfidence: 84,
            suspectedParts: [
                LocalizedText(vi: "Cụm cáp loa trong / Face ID / Cảm biến tiệm cận", en: "Earpiece / Proximity / Face ID Flex"),
                LocalizedText(vi: "Cáp sạc / Cáp nút nguồn (chứa cảm biến gắn vào AOP)", en: "Charging Port Flex / Power Flex (AOP-linked sensors)"),
                LocalizedText(vi: "IC cảm biến (Gyro / Accel) trên mainboard", en: "Gyroscope / Accelerometer IC on logic board")
            ],
            recommendedActions: [
                LocalizedText(vi: "Tháo lần lượt từng cáp ngoại vi (loa trong, cáp sạc, camera) để cô lập linh kiện gây treo AOP.", en: "Isolate peripherals one by one (earpiece flex, charging flex, cameras) to find the culprit.")
            ]
        ),

        // DCP / Display Panic
        Rule(
            code: "DCP_DISPLAY_PANIC",
            patterns: ["DCP PANIC", "IOMFB", "AppleMobileCLCD", "dcpext", "RTKit: dcp"],
            title: LocalizedText(
                vi: "Lỗi DCP Panic / Hiển thị (Màn hình / Cáp màn hình)",
                en: "DCP Panic / Display Subsystem Fault"
            ),
            summary: LocalizedText(
                vi: "Bộ đồng xử lý hiển thị (DCP) hoặc khung hình (IOMFB) bị lỗi giao tiếp với tấm nền màn hình.",
                en: "Display Coprocessor (DCP) or Framebuffer (IOMFB) failed to communicate with the display panel."
            ),
            category: .displayCoprocessor,
            severity: .high,
            baseConfidence: 87,
            suspectedParts: [
                LocalizedText(vi: "Màn hình / Cáp màn hình (đặc biệt sau khi rơi vỡ hoặc ép kính)", en: "Display assembly / Display flex (especially after drop or refurb)"),
                LocalizedText(vi: "Socket màn hình hoặc mạch cấp áp hiển thị (Chestnut/PMIC)", en: "Display FPC connector or display power rails")
            ],
            recommendedActions: [
                LocalizedText(vi: "Thử gắn một màn hình zin khác để kiểm tra loại trừ lỗi màn hình.", en: "Test with a known-good OEM display panel."),
                LocalizedText(vi: "Kiểm tra socket màn hình trên mainboard xem có lỏng hoặc chập chân không.", en: "Inspect the display FPC connector for loose seating or shorts.")
            ]
        ),

        // Baseband / Modem
        Rule(
            code: "BASEBAND_MODEM_PANIC",
            patterns: ["AppleBaseband", "Baseband", "CommCenter", "ICE16", "ICE18", "MAV16", "MAV20", "BB_PANIC"],
            title: LocalizedText(
                vi: "Lỗi IC Sóng / Modem di động (Baseband)",
                en: "Baseband / Cellular Modem Fault"
            ),
            summary: LocalizedText(
                vi: "Modem di động (Baseband) không phản hồi hoặc sập nguồn. Thường đi kèm hiện tượng 'Đang tìm kiếm...', 'Không có dịch vụ' hoặc mất IMEI/Vi chương trình Modem.",
                en: "Cellular baseband processor crashed or failed to boot. Often accompanied by 'Searching...', 'No Service', or missing Modem Firmware."
            ),
            category: .basebandModem,
            severity: .critical,
            baseConfidence: 87,
            suspectedParts: [
                LocalizedText(vi: "IC Sóng (Baseband CPU) hoặc IC nguồn sóng (BB PMU)", en: "Baseband CPU or Baseband PMU"),
                LocalizedText(vi: "Đứt mạch lớp giữa 2 tầng main (iPhone X trở lên)", en: "Interposer / sandwich board separation (iPhone X and newer)")
            ],
            recommendedActions: [
                LocalizedText(vi: "Vào Cài đặt → Cài đặt chung → Giới thiệu kiểm tra xem mục 'Vi chương trình Modem' có bị trống không.", en: "Check Settings → General → About → Modem Firmware to see if it is blank."),
                LocalizedText(vi: "KHÔNG nên Restore máy khi mất Baseband vì sẽ kẹt màn hình kích hoạt (Lỗi -1 / Không thể kích hoạt).", en: "DO NOT restore if Baseband is missing—device may fail activation (Error -1).")
            ]
        ),

        // Wi-Fi / Bluetooth
        Rule(
            code: "WIFI_BT_WLAN_PANIC",
            patterns: ["AppleBCMWLAN", "BCMWLAN", "WiFi", "Bluetooth", "AppleConvergedPCI"],
            title: LocalizedText(
                vi: "Lỗi IC Wi-Fi / Bluetooth (BCMWLAN)",
                en: "Wi-Fi / Bluetooth IC Fault (BCMWLAN)"
            ),
            summary: LocalizedText(
                vi: "Trình điều khiển Wi-Fi/Bluetooth gặp lỗi bus PCIe hoặc không phản hồi. Thường thấy khi nút Wi-Fi bị mờ xám hoặc máy tự khởi động lại khi bật Wi-Fi.",
                en: "Wi-Fi/Bluetooth driver encountered a PCIe bus error or timeout. Often accompanied by greyed-out Wi-Fi toggle."
            ),
            category: .wifiBluetooth,
            severity: .high,
            baseConfidence: 84,
            suspectedParts: [
                LocalizedText(vi: "IC Wi-Fi / Bluetooth trên mainboard", en: "Wi-Fi / Bluetooth module on logic board"),
                LocalizedText(vi: "Mạch nối tầng main (Interposer) bị hở sau rơi rớt", en: "Sandwich board interposer pads after drop")
            ],
            recommendedActions: [
                LocalizedText(vi: "Kiểm tra xem Wi-Fi và Bluetooth có bị mờ xám hoặc chập chờn không; cần kỹ thuật viên đo áp cấp và đóng lại/thay IC Wi-Fi.", en: "Check if Wi-Fi/Bluetooth toggles are greyed out; inspect power rails and reball/replace Wi-Fi IC.")
            ]
        ),

        // Camera / ISP
        Rule(
            code: "CAMERA_ISP_PANIC",
            patterns: ["H13ISP", "H14ISP", "H15ISP", "H16ISP", "AppleH13CamIn", "ISP_PANIC", "Camera"],
            title: LocalizedText(
                vi: "Lỗi Camera / Bộ xử lý hình ảnh (ISP)",
                en: "Camera Module / ISP Fault"
            ),
            summary: LocalizedText(
                vi: "Bộ xử lý tín hiệu hình ảnh (ISP) gặp sự cố khi giao tiếp với cụm camera sau hoặc trước.",
                en: "Image Signal Processor (ISP) failed while communicating with the rear or front camera module."
            ),
            category: .cameraISP,
            severity: .high,
            baseConfidence: 82,
            suspectedParts: [
                LocalizedText(vi: "Cụm Camera sau hoặc Camera trước", en: "Rear or Front Camera Module"),
                LocalizedText(vi: "Đường nguồn / I2C camera trên mainboard", en: "Camera power / I2C rails on logic board")
            ],
            recommendedActions: [
                LocalizedText(vi: "Thử tháo từng cụm camera (sau/trước) và kiểm tra xem lỗi panic có biến mất không.", en: "Disconnect rear/front camera modules one by one to isolate the faulty unit.")
            ]
        ),

        // Audio IC / Codec
        Rule(
            code: "AUDIO_CODEC_PANIC",
            patterns: ["CS42L", "AppleEmbeddedAudio", "AudioCodec", "AppleCSEmbeddedAudio", "mediaserverd"],
            title: LocalizedText(
                vi: "Lỗi hệ thống Âm thanh / IC Audio",
                en: "Audio Subsystem / Audio IC Fault"
            ),
            summary: LocalizedText(
                vi: "Phát hiện lỗi liên quan đến IC âm thanh (Audio Codec) hoặc dịch vụ âm thanh mediaserverd bị treo.",
                en: "Detected failure in Audio Codec IC or hung mediaserverd audio daemon."
            ),
            category: .audioSystem,
            severity: .high,
            baseConfidence: 80,
            suspectedParts: [
                LocalizedText(vi: "IC Âm thanh (Audio Codec / Amplifier)", en: "Audio Codec / Speaker Amplifier IC"),
                LocalizedText(vi: "Cáp loa ngoài / Loa trong / Cáp sạc (chứa micro)", en: "Loudspeaker / Earpiece / Charging Port Flex (mic)")
            ],
            recommendedActions: [
                LocalizedText(vi: "Kiểm tra ghi âm, loa ngoài, loa trong và gọi điện xem có bị mất tiếng hoặc treo máy không.", en: "Test Voice Memos, speakerphone, earpiece, and calls for freezes or missing audio.")
            ]
        ),

        // PMIC / I2C Bus
        Rule(
            code: "I2C_PMIC_BUS_PANIC",
            patterns: ["AppleDialogSPMI", "I2C0", "I2C1", "I2C2", "I2C3", "i2c_transfer", "PMU", "PMIC", "SPMI"],
            title: LocalizedText(
                vi: "Lỗi đường giao tiếp I2C / IC Nguồn (PMIC / SPMI)",
                en: "I2C Bus / PMIC / SPMI Communication Error"
            ),
            summary: LocalizedText(
                vi: "Một đường truyền dữ liệu I2C hoặc SPMI bị kéo thấp (chập) hoặc IC nguồn (PMIC) không phản hồi. Thường do chập tụ, vào nước, hoặc linh kiện ngoại vi chập kéo chết cả đường bus.",
                en: "An I2C or SPMI bus line is pulled low/shorted or PMIC failed to respond—often caused by liquid damage, shorted capacitor, or a faulty peripheral dragging the bus down."
            ),
            category: .logicBoardIC,
            severity: .critical,
            baseConfidence: 85,
            suspectedParts: [
                LocalizedText(vi: "Linh kiện ngoại vi đang chập đường I2C (Cáp sạc, Loa trong, Camera, Màn hình)", en: "Peripheral shorting the I2C bus (Charging flex, Earpiece, Camera, Display)"),
                LocalizedText(vi: "IC nguồn (PMIC) hoặc tụ lọc trên đường I2C trên mainboard", en: "PMIC or shorted filter cap on I2C bus")
            ],
            recommendedActions: [
                LocalizedText(vi: "Tháo hết cáp ngoại vi chỉ để main + màn hình + pin để xem lỗi I2C có hết không.", en: "Test bare board (logic board + known-good screen + battery) to rule out external flexes."),
                LocalizedText(vi: "Đo tổng trở 2 đường SDA/SCL của bus I2C được nhắc tới trong log.", en: "Measure diode-mode values on SDA/SCL lines of the referenced I2C bus.")
            ]
        ),

        // CPU / RAM / Hardware Exception
        Rule(
            code: "CPU_RAM_EXCEPTION",
            patterns: ["Machine Check", "SError", "Data Abort", "Synchronous Exception", "ECC error", "L2C", "AMCC"],
            title: LocalizedText(
                vi: "Lỗi phần cứng SoC / CPU / RAM (Memory / Exception)",
                en: "SoC / CPU / RAM Hardware Exception"
            ),
            summary: LocalizedText(
                vi: "Nhân hệ điều hành ghi nhận lỗi ngoại lệ phần cứng trực tiếp ở mức CPU hoặc bộ nhớ RAM (SError / Data Abort / AMCC).",
                en: "Kernel encountered a low-level CPU or RAM hardware exception (SError / Data Abort / AMCC)."
            ),
            category: .logicBoardIC,
            severity: .critical,
            baseConfidence: 83,
            suspectedParts: [
                LocalizedText(vi: "CPU / RAM (bong chân sau rơi mạnh hoặc cong main)", en: "SoC / RAM (cracked solder balls after heavy impact or bent board)"),
                LocalizedText(vi: "Đường nguồn cấp CPU / RAM (PMIC)", en: "CPU / RAM power rails (PMIC)")
            ],
            recommendedActions: [
                LocalizedText(vi: "Nếu lỗi xảy ra liên tục ngay cả sau khi Restore DFU, máy cần kỹ thuật viên kiểm tra mainboard (CPU/RAM/nguồn).", en: "If this repeats even after a clean DFU restore, logic board-level CPU/RAM diagnostics are required.")
            ]
        ),

        // Watchdog / Software Daemons
        Rule(
            code: "USERSPACE_WATCHDOG_OS",
            patterns: ["SpringBoard", "backboardd", "WindowServer", "watchdogd", "userspace watchdog timeout"],
            title: LocalizedText(
                vi: "Treo tiến trình hệ thống (Userspace Watchdog Timeout)",
                en: "System Daemon Hang (Userspace Watchdog Timeout)"
            ),
            summary: LocalizedText(
                vi: "Một tiến trình cốt lõi của iOS (SpringBoard, backboardd, WindowServer...) bị treo quá thời gian cho phép nên hệ thống buộc phải khởi động lại.",
                en: "A core iOS daemon (SpringBoard, backboardd, WindowServer, etc.) stopped responding, triggering a watchdog reboot."
            ),
            category: .softwareOS,
            severity: .medium,
            baseConfidence: 74,
            suspectedParts: [
                LocalizedText(vi: "Lỗi phần mềm iOS / Tweak / Bộ nhớ trong gần đầy", en: "iOS software bug / Tweak conflict / Nearly full storage"),
                LocalizedText(vi: "Cảm biến ngoại vi nếu đi kèm thermalmonitord", en: "External sensor flex if paired with thermalmonitord")
            ],
            recommendedActions: [
                LocalizedText(vi: "Giải phóng dung lượng trống (tối thiểu 5–10 GB) và cập nhật lên bản iOS ổn định.", en: "Free up storage space (at least 5–10 GB) and update to a stable iOS release."),
                LocalizedText(vi: "Kiểm tra dòng 'Missing sensor(s)' trong log để chắc chắn không phải lỗi phần cứng.", en: "Verify whether 'Missing sensor(s)' appears in the log to rule out hardware faults.")
            ]
        )
    ]

    // MARK: - Lookup Catalog for Guide Tab

    public static let knownSignatures: [KnownSignatureReference] = [
        KnownSignatureReference(
            id: "sig_prs0",
            keyword: "Prs0 / 0x800",
            category: .chargingPortFlex,
            severity: .critical,
            title: LocalizedText(vi: "Cảm biến áp suất (Barometer) — Reboot 3 phút", en: "Barometer Sensor — 3-Min Reboot"),
            description: LocalizedText(vi: "Mất kết nối cảm biến áp suất nằm trên cụm cáp sạc. 90%+ do hỏng cáp sạc hoặc dùng cáp sạc lô.", en: "Barometer on charging port flex is missing. >90% caused by damaged or aftermarket charging flex."),
            suspectedParts: [LocalizedText(vi: "Cáp sạc zin (Charging Port Flex)", en: "OEM Charging Port Flex")]
        ),
        KnownSignatureReference(
            id: "sig_mic1",
            keyword: "mic1 / 0x40000",
            category: .chargingPortFlex,
            severity: .critical,
            title: LocalizedText(vi: "Cảm biến Mic dưới — Reboot 3 phút", en: "Lower Mic Sensor — 3-Min Reboot"),
            description: LocalizedText(vi: "Cảm biến nhiệt trên mic dưới (cụm cáp sạc) không phản hồi với thermalmonitord.", en: "Thermal sensor on the lower microphone (charging port flex) is unresponsive."),
            suspectedParts: [LocalizedText(vi: "Cáp sạc zin (Charging Port Flex)", en: "OEM Charging Port Flex")]
        ),
        KnownSignatureReference(
            id: "sig_mic2",
            keyword: "mic2 / 0x20000 / 0x100000",
            category: .powerButtonFlex,
            severity: .critical,
            title: LocalizedText(vi: "Cảm biến Mic sau / Nút nguồn — Reboot 3 phút", en: "Rear Mic / Power Flex — 3-Min Reboot"),
            description: LocalizedText(vi: "Mất cảm biến nhiệt trên cụm cáp nút nguồn / đèn flash / mic sau (rất hay gặp sau khi thay vỏ hoặc kính lưng).", en: "Thermal sensor on power button / flash / rear mic flex failed (common after housing/back-glass repair)."),
            suspectedParts: [LocalizedText(vi: "Cáp nút nguồn / Flash / Mic sau", en: "Power / Flash / Rear Mic Flex")]
        ),
        KnownSignatureReference(
            id: "sig_tg0b",
            keyword: "TG0B / TG0V",
            category: .batteryPower,
            severity: .critical,
            title: LocalizedText(vi: "Cảm biến nhiệt độ & điện áp Pin", en: "Battery Thermal / Voltage Sensor"),
            description: LocalizedText(vi: "Không đọc được dữ liệu Pin (SWI/NTC). Thường đi kèm báo pin 1% hoặc tự tắt sau 3 phút.", en: "Cannot read battery data line (SWI/NTC). Often accompanied by 1% battery reading or 3-min reboot."),
            suspectedParts: [LocalizedText(vi: "Pin / Chân pin / Đường SWI trên main", en: "Battery / Battery Connector / SWI line")]
        ),
        KnownSignatureReference(
            id: "sig_prox",
            keyword: "ALS / Prox / 0x400000 / 0x800000",
            category: .earpieceProximityFlex,
            severity: .high,
            title: LocalizedText(vi: "Cảm biến ánh sáng / Tiệm cận (Loa trong)", en: "ALS / Proximity Sensor (Earpiece Flex)"),
            description: LocalizedText(vi: "Chập hoặc đứt cụm cáp loa trong / Face ID (hay gặp sau khi máy vào nước ở loa trên).", en: "Shorted or torn earpiece/proximity flex (often after liquid ingress through top speaker)."),
            suspectedParts: [LocalizedText(vi: "Cụm loa trong / Cảm biến tiệm cận", en: "Earpiece / Proximity Flex")]
        ),
        KnownSignatureReference(
            id: "sig_ans2",
            keyword: "ANS2 / SART / NVMe / APFS",
            category: .nandStorage,
            severity: .critical,
            title: LocalizedText(vi: "Lỗi ổ cứng NAND / Bộ nhớ trong", en: "NAND Storage Controller Fault"),
            description: LocalizedText(vi: "Lỗi đọc/ghi NAND Flash. Cần sao lưu dữ liệu ngay lập tức.", en: "NAND read/write failure. Back up data immediately."),
            suspectedParts: [LocalizedText(vi: "Ổ cứng NAND trên mainboard", en: "NAND Flash IC")]
        ),
        KnownSignatureReference(
            id: "sig_smc",
            keyword: "SMC PANIC",
            category: .batteryPower,
            severity: .critical,
            title: LocalizedText(vi: "Lỗi quản lý nguồn / IC Sạc (SMC)", en: "SMC Power / Charging Fault"),
            description: LocalizedText(vi: "Lỗi giao tiếp giữa SMC với Pin, cáp sạc hoặc IC sạc (Hydra/Tristar/Tigris).", en: "SMC failed communicating with battery, charging flex, or charging IC."),
            suspectedParts: [LocalizedText(vi: "Pin / Cáp sạc / IC sạc / PMIC", en: "Battery / Charging Flex / Charging IC / PMIC")]
        ),
        KnownSignatureReference(
            id: "sig_aop",
            keyword: "AOP PANIC",
            category: .earpieceProximityFlex,
            severity: .high,
            title: LocalizedText(vi: "Lỗi bộ đồng xử lý cảm biến (AOP)", en: "Always-On Processor (AOP) Panic"),
            description: LocalizedText(vi: "Cảm biến ngoại vi hoặc IC cảm biến trên main làm treo bộ xử lý AOP.", en: "External flex sensor or board sensor IC crashed the AOP coprocessor."),
            suspectedParts: [LocalizedText(vi: "Cụm loa trong / Cáp sạc / IC cảm biến", en: "Earpiece Flex / Charging Flex / Sensor IC")]
        ),
        KnownSignatureReference(
            id: "sig_dcp",
            keyword: "DCP PANIC / IOMFB",
            category: .displayCoprocessor,
            severity: .high,
            title: LocalizedText(vi: "Lỗi hiển thị / Màn hình (DCP)", en: "Display Coprocessor (DCP) Panic"),
            description: LocalizedText(vi: "Mất kết nối hoặc lỗi tấm nền màn hình / cáp màn hình.", en: "Display panel or flex cable communication error."),
            suspectedParts: [LocalizedText(vi: "Màn hình / Cáp màn hình / Socket màn hình", en: "Display Assembly / Display FPC")]
        ),
        KnownSignatureReference(
            id: "sig_bb",
            keyword: "Baseband / ICE / MAV",
            category: .basebandModem,
            severity: .critical,
            title: LocalizedText(vi: "Lỗi IC Sóng / Modem (Baseband)", en: "Baseband / Cellular Modem Fault"),
            description: LocalizedText(vi: "Sập modem sóng, hay kèm mất dịch vụ hoặc trống mục Vi chương trình Modem.", en: "Modem crash, often paired with No Service or blank Modem Firmware."),
            suspectedParts: [LocalizedText(vi: "IC Baseband / BB PMU / Lớp giữa main 2 tầng", en: "Baseband CPU / BB PMU / Interposer")]
        ),
        KnownSignatureReference(
            id: "sig_reset",
            keyword: "ResetCounter (bug_type 115)",
            category: .resetLoop,
            severity: .medium,
            title: LocalizedText(vi: "Bộ đếm khởi động lại bất thường", en: "Unexpected Reset Counter"),
            description: LocalizedText(vi: "Ghi nhận mỗi khi máy sập nguồn hoặc tự khởi động lại đột ngột. Nếu tăng liên tục kèm panic-full là dấu hiệu lỗi phần cứng rõ rệt.", en: "Logged whenever the device reboots unexpectedly. Rapidly increasing counts paired with panic-full strongly indicate hardware failure."),
            suspectedParts: [LocalizedText(vi: "Pin (sụt áp) / Nguồn PMIC / Lỗi phần cứng kèm theo", en: "Battery (voltage sag) / PMIC / Paired Panic Hardware")]
        )
    ]
}
