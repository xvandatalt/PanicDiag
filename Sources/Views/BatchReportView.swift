import SwiftUI

struct BatchReportView: View {
    @EnvironmentObject var localization: LocalizationManager
    let report: BatchDiagnosisReport

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                summaryHeaderCard
                recurringFaultsCard
                includedLogsCard
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground).edgesIgnoringSafeArea(.all))
        .navigationTitle(localization.text("Báo cáo tổng hợp", "Batch Report"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                statPill(
                    title: localization.text("Tổng file", "Total"),
                    value: "\(report.logs.count)",
                    color: .accentColor
                )
                statPill(
                    title: "Panic Full",
                    value: "\(report.panicCount)",
                    color: .red
                )
                statPill(
                    title: "ResetCounter",
                    value: "\(report.resetCounterCount)",
                    color: .orange
                )
            }

            if let avg = report.averageIntervalMinutes {
                Text(String(
                    format: localization.text("Khoảng cách sập nguồn trung bình: %.1f phút", "Average interval between crashes: %.1f min"),
                    avg
                ))
                .font(.caption.bold())
                .foregroundColor(avg <= 5.5 ? .red : .secondary)
            }

            Divider()

            Text(localization.text("Kết luận tổng hợp:", "Overall Conclusion:"))
                .font(.caption.bold())
                .foregroundColor(.secondary)
            Text(report.overallConclusion.value(localization.language))
                .font(.subheadline)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private func statPill(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.bold())
                .foregroundColor(color)
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.1))
        .cornerRadius(10)
    }

    private var recurringFaultsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.text("Lỗi lặp lại & Mức độ ưu tiên", "Recurring Faults & Priority"))
                .font(.headline)

            ForEach(report.recurringFaults) { group in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: group.category.systemImage)
                            .foregroundColor(group.severity.color)
                        Text(group.title.value(localization.language))
                            .font(.subheadline.bold())
                        Spacer()
                        Text("\(group.occurrences)/\(group.totalLogs)")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(group.severity.color.opacity(0.16))
                            .foregroundColor(group.severity.color)
                            .cornerRadius(6)
                    }

                    Text(localization.text(
                        "Nhóm: \(group.category.label(lang: .vietnamese)) • Tin cậy: \(group.boostedConfidence)%",
                        "Category: \(group.category.label(lang: .english)) • Confidence: \(group.boostedConfidence)%"
                    ))
                    .font(.caption)
                    .foregroundColor(.secondary)

                    if let topPart = group.suspectedParts.first {
                        Text(localization.text("Ưu tiên kiểm tra: ", "Check first: ") + topPart.value(localization.language))
                            .font(.caption)
                            .foregroundColor(.primary)
                    }
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(12)
            }
        }
    }

    private var includedLogsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.text("Danh sách file đã phân tích", "Analyzed Files"))
                .font(.headline)

            ForEach(report.logs) { log in
                NavigationLink(destination: DiagnosisDetailView(log: log)) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(log.highestSeverity.color)
                            .frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(log.fileName)
                                .font(.caption.bold())
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Text(log.primaryFinding?.title.value(localization.language) ?? log.kind.displayName(lang: localization.language))
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(12)
                }
            }
        }
    }
}
