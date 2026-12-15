import SwiftUI

struct DiagnoseHomeView: View {
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var historyStore: LogHistoryStore

    @Binding var incomingLog: ParsedDiagnosticLog?
    @Binding var importErrorMessage: String?

    @State private var showFilePicker = false
    @State private var showPasteSheet = false
    @State private var showSamplesSheet = false
    @State private var pastedText = ""
    @State private var latestSingleLog: ParsedDiagnosticLog?
    @State private var latestBatchReport: BatchDiagnosisReport?
    @State private var showErrorAlert = false

    private let parser = IPSLogParser()
    private let batchAnalyzer = BatchAnalyzer()

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 16) {
                    heroHeaderCard
                    actionButtonsSection

                    if let batch = latestBatchReport {
                        batchSummaryPreviewCard(batch)
                    } else if let single = latestSingleLog {
                        singleResultPreviewCard(single)
                    } else {
                        quickTipsCard
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground).edgesIgnoringSafeArea(.all))
            .navigationTitle("PanicDiag")
            .navigationBarItems(trailing: languageToggleButton)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .sheet(isPresented: $showFilePicker) {
            DocumentPickerView(allowsMultipleSelection: true) { urls in
                showFilePicker = false
                processPickedURLs(urls)
            } onCancel: {
                showFilePicker = false
            }
        }
        .sheet(isPresented: $showPasteSheet) {
            pasteLogSheet
        }
        .sheet(isPresented: $showSamplesSheet) {
            sampleLogsSheet
        }
        .onChange(of: incomingLog) { newLog in
            if let log = newLog {
                latestBatchReport = nil
                latestSingleLog = log
                incomingLog = nil
            }
        }
        .onChange(of: importErrorMessage) { msg in
            if msg != nil {
                showErrorAlert = true
            }
        }
        .alert(isPresented: $showErrorAlert) {
            Alert(
                title: Text(localization.text("Không thể đọc tệp", "Unable to Read File")),
                message: Text(importErrorMessage ?? ""),
                dismissButton: .default(Text("OK")) {
                    importErrorMessage = nil
                }
            )
        }
    }

    private var languageToggleButton: some View {
        Button(action: { localization.toggle() }) {
            Text(localization.language.shortLabel)
                .font(.caption.bold())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.15))
                .foregroundColor(.accentColor)
                .cornerRadius(8)
        }
    }

    private var heroHeaderCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.path.ecg.rectangle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.text("Chẩn đoán Panic Full & Reset Counter", "Panic Full & Reset Counter Diagnostics"))
                        .font(.headline)
                    Text(localization.text("iOS 14 – 27 • Không cần TrollStore / Jailbreak • 100% Offline", "iOS 14 – 27 • No Special Entitlements • 100% Offline"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Text(localization.text(
                "Chọn 1 hoặc nhiều file .ips / .ips.synced / .panic / .log từ ứng dụng Tệp (Files) để phát hiện nhanh lỗi cáp sạc, pin, cảm biến, ổ cứng NAND, sóng Baseband hoặc nguồn.",
                "Pick one or multiple .ips / .ips.synced / .panic / .log files from the Files app to identify charging flex, battery, sensor, NAND, baseband, or power faults."
            ))
            .font(.subheadline)
            .foregroundColor(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private var actionButtonsSection: some View {
        VStack(spacing: 10) {
            Button(action: { showFilePicker = true }) {
                HStack {
                    Image(systemName: "folder.badge.plus")
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(localization.text("Chọn file từ Tệp (Files Picker)", "Import from Files Picker"))
                            .font(.headline)
                        Text(localization.text("Hỗ trợ chọn nhiều file panic-full & ResetCounter cùng lúc", "Supports selecting multiple panic-full & ResetCounter files"))
                            .font(.caption)
                            .opacity(0.9)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                }
                .foregroundColor(.white)
                .padding()
                .background(Color.accentColor)
                .cornerRadius(14)
            }

            HStack(spacing: 10) {
                Button(action: {
                    pastedText = UIPasteboard.general.string ?? ""
                    showPasteSheet = true
                }) {
                    HStack {
                        Image(systemName: "doc.on.clipboard")
                        Text(localization.text("Dán nội dung log", "Paste Raw Log"))
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.secondarySystemGroupedBackground))
                    .foregroundColor(.primary)
                    .cornerRadius(12)
                }

                Button(action: { showSamplesSheet = true }) {
                    HStack {
                        Image(systemName: "sparkles")
                        Text(localization.text("Thử log mẫu", "Try Samples"))
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.secondarySystemGroupedBackground))
                    .foregroundColor(.primary)
                    .cornerRadius(12)
                }
            }
        }
    }

    private func singleResultPreviewCard(_ log: ParsedDiagnosticLog) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(log.kind.shortBadge)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(log.highestSeverity.color.opacity(0.18))
                    .foregroundColor(log.highestSeverity.color)
                    .cornerRadius(6)
                Spacer()
                Text(log.deviceMarketingName)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            if let primary = log.primaryFinding {
                Text(primary.title.value(localization.language))
                    .font(.headline)
                    .foregroundColor(.primary)

                Text(primary.summary.value(localization.language))
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                HStack(spacing: 12) {
                    Label("\(primary.confidence)%", systemImage: "checkmark.seal.fill")
                        .font(.caption.bold())
                        .foregroundColor(primary.severity.color)
                    Label(primary.category.label(lang: localization.language), systemImage: primary.category.systemImage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            NavigationLink(destination: DiagnosisDetailView(log: log)) {
                HStack {
                    Text(localization.text("Xem chi tiết chẩn đoán & linh kiện nghi ngờ", "View Full Diagnosis & Suspected Parts"))
                        .font(.subheadline.bold())
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                }
                .foregroundColor(.accentColor)
                .padding(.top, 4)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private func batchSummaryPreviewCard(_ batch: BatchDiagnosisReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(localization.text("PHÂN TÍCH GỘP \(batch.logs.count) FILE", "BATCH REPORT (\(batch.logs.count) FILES)"))
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.18))
                    .foregroundColor(.accentColor)
                    .cornerRadius(6)
                Spacer()
                Text("Panic: \(batch.panicCount) • Reset: \(batch.resetCounterCount)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Text(batch.overallConclusion.value(localization.language))
                .font(.subheadline)
                .foregroundColor(.primary)

            NavigationLink(destination: BatchReportView(report: batch)) {
                HStack {
                    Text(localization.text("Mở báo cáo tổng hợp chi tiết", "Open Full Batch Report"))
                        .font(.subheadline.bold())
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                }
                .foregroundColor(.accentColor)
                .padding(.top, 4)
            }
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private var quickTipsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(localization.text("Cách lấy file nhanh trên iPhone/iPad", "How to Export Logs on iPhone/iPad"))
                .font(.subheadline.bold())
            tipRow(num: "1", text: localization.text(
                "Vào Cài đặt → Quyền riêng tư & Bảo mật → Phân tích & Cải tiến → Dữ liệu phân tích.",
                "Open Settings → Privacy & Security → Analytics & Improvements → Analytics Data."
            ))
            tipRow(num: "2", text: localization.text(
                "Tìm file bắt đầu bằng 'panic-full-' hoặc 'ResetCounter-'.",
                "Find files starting with 'panic-full-' or 'ResetCounter-'."
            ))
            tipRow(num: "3", text: localization.text(
                "Bấm nút Chia sẻ (góc trên phải) → chọn 'Lưu vào Tệp' (Save to Files) hoặc mở trực tiếp bằng PanicDiag.",
                "Tap Share (top-right) → choose 'Save to Files' or open directly in PanicDiag."
            ))
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground))
        .cornerRadius(14)
    }

    private func tipRow(num: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(num)
                .font(.caption.bold())
                .frame(width: 20, height: 20)
                .background(Color.accentColor.opacity(0.15))
                .foregroundColor(.accentColor)
                .clipShape(Circle())
            Text(text)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var pasteLogSheet: some View {
        NavigationView {
            VStack(spacing: 12) {
                Text(localization.text("Dán nội dung file panic-full hoặc ResetCounter vào bên dưới:", "Paste panic-full or ResetCounter log text below:"))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                TextEditor(text: $pastedText)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )

                Button(action: {
                    let parsed = parser.parse(rawContent: pastedText, fileName: "pasted-log.ips")
                    historyStore.add(parsed)
                    latestBatchReport = nil
                    latestSingleLog = parsed
                    showPasteSheet = false
                }) {
                    Text(localization.text("Phân tích ngay", "Analyze Now"))
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : Color.accentColor)
                        .cornerRadius(12)
                }
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding()
            .navigationTitle(localization.text("Dán nội dung log", "Paste Raw Log"))
            .navigationBarItems(leading: Button(localization.text("Đóng", "Close")) {
                showPasteSheet = false
            })
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var sampleLogsSheet: some View {
        NavigationView {
            List {
                ForEach(SampleLogsProvider.samples) { sample in
                    Button(action: {
                        let parsed = parser.parse(rawContent: sample.content, fileName: sample.fileName)
                        historyStore.add(parsed)
                        latestBatchReport = nil
                        latestSingleLog = parsed
                        showSamplesSheet = false
                    }) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(sample.title.value(localization.language))
                                .font(.subheadline.bold())
                                .foregroundColor(.primary)
                            Text(sample.fileName)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Button(action: {
                    let allParsed = SampleLogsProvider.samples.map {
                        parser.parse(rawContent: $0.content, fileName: $0.fileName)
                    }
                    historyStore.add(contentsOf: allParsed)
                    latestSingleLog = nil
                    latestBatchReport = batchAnalyzer.analyze(logs: allParsed)
                    showSamplesSheet = false
                }) {
                    HStack {
                        Image(systemName: "square.stack.3d.up.fill")
                            .foregroundColor(.accentColor)
                        Text(localization.text("Chạy thử phân tích gộp cả 4 log mẫu", "Run Batch Analysis on All 4 Samples"))
                            .font(.subheadline.bold())
                            .foregroundColor(.accentColor)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle(localization.text("Log mẫu kiểm thử", "Sample Logs"))
            .navigationBarItems(leading: Button(localization.text("Đóng", "Close")) {
                showSamplesSheet = false
            })
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private func processPickedURLs(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        var parsedLogs: [ParsedDiagnosticLog] = []
        var firstError: String?

        for url in urls {
            do {
                let parsed = try parser.parseFile(at: url)
                parsedLogs.append(parsed)
            } catch {
                if firstError == nil {
                    firstError = "\(url.lastPathComponent): \(error.localizedDescription)"
                }
            }
        }

        if parsedLogs.isEmpty {
            importErrorMessage = firstError ?? localization.text("Không đọc được file nào.", "No readable files found.")
            return
        }

        historyStore.add(contentsOf: parsedLogs)
        if parsedLogs.count == 1 {
            latestBatchReport = nil
            latestSingleLog = parsedLogs.first
        } else {
            latestSingleLog = nil
            latestBatchReport = batchAnalyzer.analyze(logs: parsedLogs)
        }
    }
}
