import Foundation
import Combine

public enum AppLanguage: String, Codable, CaseIterable {
    case vietnamese = "vi"
    case english = "en"

    public var shortLabel: String {
        switch self {
        case .vietnamese: return "VI"
        case .english: return "EN"
        }
    }
}

public final class LocalizationManager: ObservableObject {
    private static let storageKey = "panicdiag.selectedLanguage"

    @Published public var language: AppLanguage {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: Self.storageKey)
        }
    }

    public init() {
        if let saved = UserDefaults.standard.string(forKey: Self.storageKey),
           let parsed = AppLanguage(rawValue: saved) {
            self.language = parsed
        } else {
            self.language = .vietnamese
        }
    }

    public func toggle() {
        language = (language == .vietnamese) ? .english : .vietnamese
    }

    public func text(_ vi: String, _ en: String) -> String {
        return language == .vietnamese ? vi : en
    }
}
