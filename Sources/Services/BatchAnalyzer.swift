import Foundation

public struct BatchAnalyzer {
    public init() {}

    public func analyze(logs: [ParsedDiagnosticLog]) -> BatchDiagnosisReport {
        let sortedLogs = logs.sorted { lhs, rhs in
            let lDate = lhs.parsedDate ?? lhs.analyzedAt
            let rDate = rhs.parsedDate ?? rhs.analyzedAt
            return lDate > rDate
        }

        let panicCount = sortedLogs.filter { $0.kind == .panicFull || $0.kind == .panicBase }.count
        let resetCounterCount = sortedLogs.filter { $0.kind == .resetCounter }.count

        // Group findings by rule code across all logs
        var grouped: [String: (finding: DiagnosisFinding, count: Int)] = [:]
        for log in sortedLogs {
            var seenInThisLog = Set<String>()
            for finding in log.findings {
                guard !seenInThisLog.contains(finding.code) else { continue }
                seenInThisLog.insert(finding.code)
                if let existing = grouped[finding.code] {
                    let best = finding.confidence > existing.finding.confidence ? finding : existing.finding
                    grouped[finding.code] = (best, existing.count + 1)
                } else {
                    grouped[finding.code] = (finding, 1)
                }
            }
        }

        let recurring: [RecurringFaultGroup] = grouped.values.map { item in
            let boost = min(12, max(0, (item.count - 1) * 4))
            return RecurringFaultGroup(
                id: item.finding.code,
                code: item.finding.code,
                title: item.finding.title,
                category: item.finding.category,
                severity: item.finding.severity,
                occurrences: item.count,
                totalLogs: sortedLogs.count,
                boostedConfidence: min(99, item.finding.confidence + boost),
                suspectedParts: item.finding.suspectedParts
            )
        }.sorted { lhs, rhs in
            if lhs.occurrences != rhs.occurrences {
                return lhs.occurrences > rhs.occurrences
            }
            if lhs.severity != rhs.severity {
                return lhs.severity > rhs.severity
            }
            return lhs.boostedConfidence > rhs.boostedConfidence
        }

        // Compute average interval between timestamps if >= 2 dated logs
        let dated = sortedLogs.compactMap { $0.parsedDate }.sorted()
        var avgIntervalMinutes: Double? = nil
        if dated.count >= 2 {
            var intervals: [TimeInterval] = []
            for idx in 1..<dated.count {
                let diff = dated[idx].timeIntervalSince(dated[idx - 1])
                if diff > 0 && diff < 60 * 60 * 24 * 7 {
                    intervals.append(diff)
                }
            }
            if !intervals.isEmpty {
                let avgSeconds = intervals.reduce(0, +) / Double(intervals.count)
                avgIntervalMinutes = avgSeconds / 60.0
            }
        }

        let conclusion = buildConclusion(
            total: sortedLogs.count,
            panicCount: panicCount,
            resetCounterCount: resetCounterCount,
            recurring: recurring,
            avgIntervalMinutes: avgIntervalMinutes
        )

        return BatchDiagnosisReport(
            logs: sortedLogs,
            panicCount: panicCount,
            resetCounterCount: resetCounterCount,
            recurringFaults: recurring,
            averageIntervalMinutes: avgIntervalMinutes,
            overallConclusion: conclusion
        )
    }

    private func buildConclusion(
        total: Int,
        panicCount: Int,
        resetCounterCount: Int,
        recurring: [RecurringFaultGroup],
        avgIntervalMinutes: Double?
    ) -> LocalizedText {
        guard let top = recurring.first else {
            return LocalizedText(
                vi: "Chưa phát hiện dấu hiệu lỗi phần cứng rõ ràng trong \(total) file đã chọn.",
                en: "No clear hardware fault signature found across \(total) selected files."
            )
        }

        var intervalHintVi = ""
        var intervalHintEn = ""
        if let mins = avgIntervalMinutes {
            if mins <= 5.5 {
                intervalHintVi = String(format: " Chu kỳ sập nguồn trung bình ~%.1f phút (rất điển hình của bệnh reboot 3 phút).", mins)
                intervalHintEn = String(format: " Average reboot interval is ~%.1f min (classic 3-minute reboot loop).", mins)
            } else {
                intervalHintVi = String(format: " Khoảng cách trung bình giữa các log: %.1f phút.", mins)
                intervalHintEn = String(format: " Average interval between logs: %.1f min.", mins)
            }
        }

        if top.occurrences >= 2 {
            return LocalizedText(
                vi: "Lỗi '\(top.title.vi)' lặp lại trên \(top.occurrences)/\(total) file (độ tin cậy \(top.boostedConfidence)%). Rất cao khả năng hỏng phần cứng thuộc nhóm \(top.category.label(lang: .vietnamese)).\(intervalHintVi)",
                en: "'\(top.title.en)' repeats across \(top.occurrences)/\(total) logs (\(top.boostedConfidence)% confidence). Strongly indicates hardware fault in \(top.category.label(lang: .english)).\(intervalHintEn)"
            )
        }

        if panicCount == 0 && resetCounterCount >= 2 {
            return LocalizedText(
                vi: "Ghi nhận \(resetCounterCount) file ResetCounter liên tiếp mà không kèm Panic Full — ưu tiên kiểm tra Pin (sụt áp), IC nguồn hoặc lỗi phần mềm.\(intervalHintVi)",
                en: "Recorded \(resetCounterCount) ResetCounter logs without Panic Full — prioritize checking Battery (voltage sag), PMIC, or iOS software.\(intervalHintEn)"
            )
        }

        return LocalizedText(
            vi: "Kết luận chính: \(top.title.vi) (độ tin cậy \(top.boostedConfidence)%).\(intervalHintVi)",
            en: "Primary finding: \(top.title.en) (\(top.boostedConfidence)% confidence).\(intervalHintEn)"
        )
    }
}
