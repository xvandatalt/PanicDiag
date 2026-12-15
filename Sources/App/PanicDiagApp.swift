import SwiftUI

@main
struct PanicDiagApp: App {
    @StateObject private var localization = LocalizationManager()
    @StateObject private var historyStore = LogHistoryStore()
    @State private var incomingLog: ParsedDiagnosticLog?
    @State private var importErrorMessage: String?

    var body: some Scene {
        WindowGroup {
            MainTabView(incomingLog: $incomingLog, importErrorMessage: $importErrorMessage)
                .environmentObject(localization)
                .environmentObject(historyStore)
                .onOpenURL { url in
                    handleIncomingURL(url)
                }
        }
    }

    private func handleIncomingURL(_ url: URL) {
        let parser = IPSLogParser()
        do {
            let parsed = try parser.parseFile(at: url)
            historyStore.add(parsed)
            incomingLog = parsed
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }
}
