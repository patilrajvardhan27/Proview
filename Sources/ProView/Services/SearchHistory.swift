import Foundation
import Observation

/// One search the person made.
struct SearchEntry: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case words, question

        var title: String {
            switch self {
            case .words: return "Find"
            case .question: return "Question"
            }
        }

        var symbol: String {
            switch self {
            case .words: return "magnifyingglass"
            case .question: return "sparkles"
            }
        }
    }

    var id: UUID
    var kind: Kind
    var query: String
    /// The document searched.
    var context: String
    var date: Date
}

/// The person's search history, kept on this Mac only (Application Support) and nowhere else.
/// Settings turns it off and shows or clears it.
@Observable
final class SearchHistory {
    static let shared = SearchHistory()

    private(set) var entries: [SearchEntry] = []
    private static let limit = 500
    private var pendingWordSearch: Task<Void, Never>?

    private init() {
        reload()
    }

    private var isEnabled: Bool { AppPreferences.keepsSearchHistory }

    private var fileURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ProView", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("search-history.json")
    }

    // MARK: Recording

    func record(_ kind: SearchEntry.Kind, _ query: String, in context: String) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isEnabled, !text.isEmpty else { return }
        let now = Date()
        // The same search again moments later just moves to the top.
        entries.removeAll { $0.kind == kind && $0.query == text && $0.context == context }
        entries.insert(SearchEntry(id: UUID(), kind: kind, query: text, context: context, date: now), at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
        persist()
    }

    /// Word search runs as you type: record the query once typing settles, not every keystroke.
    func noteWordSearch(_ query: String, in context: String) {
        pendingWordSearch?.cancel()
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { return }
        pendingWordSearch = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            record(.words, text, in: context)
        }
    }

    func remove(_ entry: SearchEntry) {
        entries.removeAll { $0.id == entry.id }
        persist()
    }

    func clear() {
        entries = []
        persist()
    }

    // MARK: Storage

    func reload() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? Data(contentsOf: fileURL)).flatMap { try? decoder.decode([SearchEntry].self, from: $0) } ?? []
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
