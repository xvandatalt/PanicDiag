import SwiftUI

struct MainTabView: View {
    @EnvironmentObject var localization: LocalizationManager
    @Binding var incomingLog: ParsedDiagnosticLog?
    @Binding var importErrorMessage: String?

    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            DiagnoseHomeView(incomingLog: $incomingLog, importErrorMessage: $importErrorMessage)
                .tabItem {
                    Image(systemName: "stethoscope")
                    Text(localization.text("Chẩn đoán", "Diagnose"))
                }
                .tag(0)

            HistoryView()
                .tabItem {
                    Image(systemName: "clock.arrow.circlepath")
                    Text(localization.text("Lịch sử", "History"))
                }
                .tag(1)

            GuideAndLookupView()
                .tabItem {
                    Image(systemName: "book.closed.fill")
                    Text(localization.text("Tra cứu", "Guide"))
                }
                .tag(2)
        }
        .onChange(of: incomingLog) { newValue in
            if newValue != nil {
                selectedTab = 0
            }
        }
    }
}
