import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var historyStore: LogHistoryStore
    @State private var showClearAlert = false

    var body: some View {
        NavigationView {
            Group {
                if historyStore.items.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 44))
                            .foregroundColor(.secondary)
                        Text(localization.text("Chưa có lịch sử phân tích", "No Diagnosis History Yet"))
                            .font(.headline)
                        Text(localization.text(
                            "Các file panic-full và ResetCounter bạn mở sẽ được lưu cục bộ tại đây để xem lại bất cứ lúc nào.",
                            "Imported panic-full and ResetCounter logs are saved locally here for quick reference."
                        ))
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                    }
                } else {
                    List {
                        ForEach(historyStore.items) { log in
                            NavigationLink(destination: DiagnosisDetailView(log: log)) {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(log.highestSeverity.color)
                                        .frame(width: 10, height: 10)
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(log.kind.shortBadge)
                                                .font(.caption2.bold())
                                                .foregroundColor(log.highestSeverity.color)
                                            Spacer()
                                            Text(log.deviceMarketingName)
                                                .font(.caption2)
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }
                                        Text(log.primaryFinding?.title.value(localization.language) ?? log.fileName)
                                            .font(.subheadline.bold())
                                            .lineLimit(2)
                                        Text(log.fileName)
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .onDelete(perform: historyStore.delete)
                    }
                    .listStyle(InsetGroupedListStyle())
                }
            }
            .navigationTitle(localization.text("Lịch sử", "History"))
            .navigationBarItems(trailing: Group {
                if !historyStore.items.isEmpty {
                    Button(localization.text("Xóa hết", "Clear")) {
                        showClearAlert = true
                    }
                    .foregroundColor(.red)
                }
            })
            .alert(isPresented: $showClearAlert) {
                Alert(
                    title: Text(localization.text("Xóa toàn bộ lịch sử?", "Clear All History?")),
                    message: Text(localization.text("Hành động này không thể hoàn tác.", "This action cannot be undone.")),
                    primaryButton: .destructive(Text(localization.text("Xóa", "Clear"))) {
                        historyStore.clearAll()
                    },
                    secondaryButton: .cancel(Text(localization.text("Hủy", "Cancel")))
                )
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }
}
