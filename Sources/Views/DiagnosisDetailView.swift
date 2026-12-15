import SwiftUI
import UIKit

struct DiagnosisDetailView: View {
    @EnvironmentObject var localization: LocalizationManager
    let log: ParsedDiagnosticLog

    @State private var showShareSheet = false
    @State private var showRawLog = false
    @State private var copiedToast = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                deviceSummaryCard
                findingsSection
                rawPanicSection
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground).edgesIgnoringSafeArea(.all))
        .navigationTitle(localization.text("Chi tiết chẩn đoán", "Diagnosis Details"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarItems(trailing: HStack(spacing: 14) {
            Button(action: copyReport) {
                Image(systemName: copiedToast ? "checkmark.circle.fill" : "doc.on.doc")
                    .foregroundColor(copiedToast ? .green : .accentColor)
            }
            Button(action: { showShareSheet = true }) {
                Image(systemName: "square.and.arrow.up")
            }
        })
        .sheet(isPresented: $showShareSheet) {
            ShareSheetView(items: [ReportExporter.formatReport(for: log, lang: localization.language)])
        }
    }

    private var deviceSummaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(log.kind.shortBadge)
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(log.highestSeverity.color.opacity(0.18))
                    .foregroundColor(log.highestSeverity.color)
                    .cornerRadius(6)
                if log.isThreeMinuteRebootPattern {
                    Text(localization.text("REBOOT 3 PHÚT", "3-MIN REBOOT"))
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.red.opacity(0.18))
                        .foregroundColor(.red)
                        .cornerRadius(6)
                }
                Spacer()
                if let bug = log.bugType {
                    Text("bug_type \(bug)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }

            Text(log.fileName)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(2)

            Divider()

            metaRow(title: localization.text("Thiết bị", "Device"), value: log.deviceMarketingName)
            if let os = log.osVersion {
                metaRow(title: "iOS / Build", value: os)
            }
            if let ts = log.timestampString {
                metaRow(title: localization.text("Thời điểm", "Timestamp"), value: ts)
            }
            if let uptime = log.uptimeSeconds {
                metaRow(title: localization.text("Thời gian chạy trước sập", "Uptime before crash"), value: "\(uptime)s")
            }
            if !log.missingSensors.isEmpty {
                metaRow(
                    title: localization.text("Cảm biến bị mất", "Missing sensor(s)"),
                    value: log.missingSensors.joined(separator: ", "),
                    highlight: .red
                )
            }
            if let daemon = log.watchdogDaemon {
                metaRow(title: "Watchdog Target", value: daemon)
            }
            if let rc = log.resetCount {
                metaRow(title: localization.text("Số lần Reset", "Reset Count"), value: "\(rc)", highlight: .orange)
            }
            if let reason = log.resetReason, !reason.isEmpty {
                metaRow(title: localization.text("Lý do Reset", "Reset Reason"), value: reason)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private func metaRow(title: String, value: String, highlight: Color? = nil) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 120, alignment: .leading)
            Text(value)
                .font(.caption.bold())
                .foregroundColor(highlight ?? .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var findingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localization.text("Kết luận chẩn đoán (\(log.findings.count))", "Diagnosis Findings (\(log.findings.count))"))
                .font(.headline)

            ForEach(log.findings) { finding in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Image(systemName: finding.category.systemImage)
                            .foregroundColor(finding.severity.color)
                            .font(.title3)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(finding.title.value(localization.language))
                                .font(.subheadline.bold())
                            HStack(spacing: 8) {
                                Text(finding.severity.label(lang: localization.language).uppercased())
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(finding.severity.color.opacity(0.18))
                                    .foregroundColor(finding.severity.color)
                                    .cornerRadius(4)
                                Text(localization.text("Độ tin cậy: \(finding.confidence)%", "Confidence: \(finding.confidence)%"))
                                    .font(.caption2.bold())
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                    }

                    Text(finding.summary.value(localization.language))
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    if !finding.suspectedParts.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(localization.text("Linh kiện nghi ngờ:", "Suspected Parts:"))
                                .font(.caption.bold())
                            ForEach(Array(finding.suspectedParts.enumerated()), id: \.offset) { _, part in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("•").foregroundColor(finding.severity.color)
                                    Text(part.value(localization.language))
                                        .font(.caption)
                                }
                            }
                        }
                    }

                    if !finding.recommendedActions.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(localization.text("Hướng xử lý gợi ý:", "Recommended Actions:"))
                                .font(.caption.bold())
                            ForEach(Array(finding.recommendedActions.enumerated()), id: \.offset) { _, act in
                                HStack(alignment: .top, spacing: 6) {
                                    Text("→").foregroundColor(.accentColor)
                                    Text(act.value(localization.language))
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }

                    if !finding.matchedEvidence.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(localization.text("Bằng chứng khớp trong log:", "Matched Evidence:"))
                                .font(.caption2.bold())
                                .foregroundColor(.secondary)
                            Text(finding.matchedEvidence.joined(separator: "  •  "))
                                .font(.system(.caption2, design: .monospaced))
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.tertiarySystemFill))
                                .cornerRadius(8)
                        }
                    }
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(14)
            }
        }
    }

    private var rawPanicSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: { showRawLog.toggle() }) {
                HStack {
                    Image(systemName: "doc.text.magnifyingglass")
                    Text(localization.text(
                        showRawLog ? "Ẩn nội dung log gốc" : "Xem nội dung panicString / log gốc",
                        showRawLog ? "Hide Raw Log" : "Inspect Raw panicString / Log"
                    ))
                    .font(.subheadline.bold())
                    Spacer()
                    Image(systemName: showRawLog ? "chevron.up" : "chevron.down")
                }
                .foregroundColor(.primary)
            }

            if showRawLog {
                let textToShow = log.panicString.isEmpty ? log.rawTextPreview : log.panicString
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(textToShow)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.primary)
                        .padding(10)
                }
                .frame(maxHeight: 280)
                .background(Color(.tertiarySystemFill))
                .cornerRadius(10)

                Button(action: {
                    UIPasteboard.general.string = textToShow
                    triggerCopiedFeedback()
                }) {
                    HStack {
                        Image(systemName: "doc.on.doc")
                        Text(localization.text("Sao chép đoạn log gốc", "Copy Raw Log Text"))
                            .font(.caption.bold())
                    }
                    .foregroundColor(.accentColor)
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private func copyReport() {
        UIPasteboard.general.string = ReportExporter.formatReport(for: log, lang: localization.language)
        triggerCopiedFeedback()
    }

    private func triggerCopiedFeedback() {
        copiedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            copiedToast = false
        }
    }
}
