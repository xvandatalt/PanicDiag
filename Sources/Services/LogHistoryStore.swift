import Foundation
import Combine

public final class LogHistoryStore: ObservableObject {
    @Published public private(set) var items: [ParsedDiagnosticLog] = []

    private let fileURL: URL
    private let maxItems = 100

    public init(fileName: String = "panicdiag_history.json") {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.fileURL = docs.appendingPathComponent(fileName)
        load()
    }

    public func add(_ log: ParsedDiagnosticLog) {
        items.removeAll { $0.id == log.id }
        items.insert(log, at: 0)
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        save()
    }

    public func add(contentsOf logs: [ParsedDiagnosticLog]) {
        for log in logs.reversed() {
            items.removeAll { $0.id == log.id }
            items.insert(log, at: 0)
        }
        if items.count > maxItems {
            items = Array(items.prefix(maxItems))
        }
        save()
    }

    public func delete(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        save()
    }

    public func clearAll() {
        items.removeAll()
        save()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path),
              let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([ParsedDiagnosticLog].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }
}
