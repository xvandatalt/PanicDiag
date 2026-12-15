import SwiftUI

struct GuideAndLookupView: View {
    @EnvironmentObject var localization: LocalizationManager
    @State private var searchText = ""

    private var filteredSignatures: [KnownSignatureReference] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if query.isEmpty {
            return PanicDiagnosisEngine.knownSignatures
        }
        return PanicDiagnosisEngine.knownSignatures.filter { sig in
            sig.keyword.lowercased().contains(query)
                || sig.title.vi.lowercased().contains(query)
                || sig.title.en.lowercased().contains(query)
                || sig.description.vi.lowercased().contains(query)
                || sig.description.en.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationView {
            List {
                Section(header: Text(localization.text("Hướng dẫn xuất file trên iOS 14 – 27", "How to Export Logs on iOS 14 – 27"))) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(localization.text("1. Mở Cài đặt (Settings) → Quyền riêng tư & Bảo mật.", "1. Open Settings → Privacy & Security."))
                            .font(.caption)
                        Text(localization.text("2. Kéo xuống chọn Phân tích & Cải tiến → Dữ liệu phân tích.", "2. Scroll down to Analytics & Improvements → Analytics Data."))
                            .font(.caption)
                        Text(localization.text("3. Tìm file 'panic-full-...' hoặc 'ResetCounter-...'.", "3. Find 'panic-full-...' or 'ResetCounter-...' files."))
                            .font(.caption)
                        Text(localization.text("4. Mở file → bấm biểu tượng Chia sẻ (góc trên phải) → Lưu vào Tệp (Save to Files) hoặc chọn mở trực tiếp bằng PanicDiag.", "4. Tap the Share button (top-right) → Save to Files or open directly in PanicDiag."))
                            .font(.caption)
                    }
                    .padding(.vertical, 4)
                }

                Section(header: Text(localization.text("Tra cứu nhanh mã lỗi Panic / Sensor", "Quick Panic & Sensor Signature Lookup"))) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField(
                            localization.text("Tìm Prs0, mic1, TG0B, ANS2, SMC...", "Search Prs0, mic1, TG0B, ANS2, SMC..."),
                            text: $searchText
                        )
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        if !searchText.isEmpty {
                            Button(action: { searchText = "" }) {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)

                    ForEach(filteredSignatures) { sig in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(sig.keyword)
                                    .font(.system(.caption, design: .monospaced).bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(sig.severity.color.opacity(0.16))
                                    .foregroundColor(sig.severity.color)
                                    .cornerRadius(6)
                                Spacer()
                                Text(sig.category.label(lang: localization.language))
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Text(sig.title.value(localization.language))
                                .font(.subheadline.bold())
                            Text(sig.description.value(localization.language))
                                .font(.caption)
                                .foregroundColor(.secondary)
                            if let part = sig.suspectedParts.first {
                                Text(localization.text("Linh kiện: ", "Part: ") + part.value(localization.language))
                                    .font(.caption2.bold())
                                    .foregroundColor(.accentColor)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle(localization.text("Tra cứu & Hướng dẫn", "Guide & Lookup"))
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
