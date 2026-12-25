import AppKit
import ReaderCore

/// How documents look when they open.
enum AppearancePreference: Int, CaseIterable {
    case normal, night, sepia, automatic

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .night: return "Night"
        case .sepia: return "Sepia"
        case .automatic: return "Match System"
        }
    }

    /// The reading appearance to use now; `automatic` follows Light and Dark Mode.
    var resolved: ReadingAppearance {
        switch self {
        case .normal: return .normal
        case .night: return .night
        case .sepia: return .sepia
        case .automatic:
            let match = NSApp?.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua])
            return match == .darkAqua ? .night : .normal
        }
    }
}

/// Initial zoom for newly opened documents.
enum ZoomPreference: Int, CaseIterable {
    case fitPage, fitWidth, actualSize

    var title: String {
        switch self {
        case .fitPage: return "Fit Page"
        case .fitWidth: return "Fit Width"
        case .actualSize: return "Actual Size"
        }
    }
}

/// Paper used when a Word document is laid out as PDF pages.
enum PaperPreference: Int, CaseIterable {
    case document, letter, a4

    var title: String {
        switch self {
        case .document: return "Use Document’s Setting"
        case .letter: return "US Letter"
        case .a4: return "A4"
        }
    }

    var size: NSSize? {
        switch self {
        case .document: return nil
        case .letter: return NSSize(width: 612, height: 792)
        case .a4: return NSSize(width: 595, height: 842)
        }
    }
}

/// Settings stored in user defaults. Every change posts `didChange`, so open
/// windows can follow along without being reopened.
enum AppPreferences {
    static let didChange = Notification.Name("ProViewPreferencesDidChange")
    static let readingHistoryCleared = Notification.Name("ProViewReadingHistoryCleared")

    private enum Key: String {
        case appearance, layout, zoom, pageGaps, showsSidebar, autoHidesSidebar
        case restoresPosition, showsPageIndicator, showsSectionIndicator, wordPictures, wordPaper
        case questionProvider, keepsSearchHistory, showsWelcome, sendsOnOpen, hasSeenGuide
    }

    private static var defaults: UserDefaults { .standard }

    private static func bool(_ key: Key, default value: Bool) -> Bool {
        defaults.object(forKey: key.rawValue) as? Bool ?? value
    }

    private static func int(_ key: Key) -> Int? {
        defaults.object(forKey: key.rawValue) as? Int
    }

    private static func set(_ value: Any, for key: Key) {
        defaults.set(value, forKey: key.rawValue)
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static var appearance: AppearancePreference {
        get { int(.appearance).flatMap(AppearancePreference.init) ?? .normal }
        set { set(newValue.rawValue, for: .appearance) }
    }

    static var layout: DisplayLayout {
        get { int(.layout).flatMap(DisplayLayout.init) ?? .singleContinuous }
        set { set(newValue.rawValue, for: .layout) }
    }

    static var zoom: ZoomPreference {
        get { int(.zoom).flatMap(ZoomPreference.init) ?? .fitPage }
        set { set(newValue.rawValue, for: .zoom) }
    }

    static var showsPageGaps: Bool {
        get { bool(.pageGaps, default: true) }
        set { set(newValue, for: .pageGaps) }
    }

    static var showsSidebar: Bool {
        get { bool(.showsSidebar, default: true) }
        set { set(newValue, for: .showsSidebar) }
    }

    static var autoHidesSidebar: Bool {
        get { bool(.autoHidesSidebar, default: true) }
        set { set(newValue, for: .autoHidesSidebar) }
    }

    static var restoresPosition: Bool {
        get { bool(.restoresPosition, default: true) }
        set { set(newValue, for: .restoresPosition) }
    }

    static var showsPageIndicator: Bool {
        get { bool(.showsPageIndicator, default: true) }
        set { set(newValue, for: .showsPageIndicator) }
    }

    static var showsSectionIndicator: Bool {
        get { bool(.showsSectionIndicator, default: true) }
        set { set(newValue, for: .showsSectionIndicator) }
    }

    /// Whether the welcome window appears when ProView starts with nothing to open.
    static var showsWelcome: Bool {
        get { bool(.showsWelcome, default: true) }
        set { set(newValue, for: .showsWelcome) }
    }

    /// Whether the guide has been shown; it opens by itself only the first time.
    static var hasSeenGuide: Bool {
        get { bool(.hasSeenGuide, default: false) }
        set { set(newValue, for: .hasSeenGuide) }
    }

    /// Whether searches are remembered (on this Mac only).
    /// Send each document to the chosen AI as soon as it opens (with a saved key),
    /// so the first question is answered faster.
    static var sendsDocumentsOnOpen: Bool {
        get { bool(.sendsOnOpen, default: true) }
        set { set(newValue, for: .sendsOnOpen) }
    }

    static var keepsSearchHistory: Bool {
        get { bool(.keepsSearchHistory, default: true) }
        set { set(newValue, for: .keepsSearchHistory) }
    }

    /// The AI platform question search sends documents to.
    static var questionProvider: AIProvider {
        get { defaults.string(forKey: Key.questionProvider.rawValue).flatMap(AIProvider.init) ?? .anthropic }
        set { set(newValue.rawValue, for: .questionProvider) }
    }

    /// The model chosen for `provider`; empty means the provider's default.
    static func questionModel(for provider: AIProvider) -> String {
        defaults.string(forKey: "questionModel." + provider.rawValue) ?? ""
    }

    static func setQuestionModel(_ model: String, for provider: AIProvider) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: "questionModel." + provider.rawValue)
        } else {
            defaults.set(trimmed, forKey: "questionModel." + provider.rawValue)
        }
        NotificationCenter.default.post(name: didChange, object: nil)
    }

    static var includesWordPictures: Bool {
        get { bool(.wordPictures, default: true) }
        set { set(newValue, for: .wordPictures) }
    }

    static var wordPaper: PaperPreference {
        get { int(.wordPaper).flatMap(PaperPreference.init) ?? .document }
        set { set(newValue.rawValue, for: .wordPaper) }
    }
}
