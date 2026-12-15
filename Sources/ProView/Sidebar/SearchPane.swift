import AppKit

/// Lists search matches with surrounding context.
final class SearchPane: SidebarContent {
    private let list = ListPane(emptyMessage: "Type in the search field to find text.")
    private weak var session: ReaderSession?
    var view: NSView { list.view }

    init(session: ReaderSession) {
        self.session = session
        list.onSelect = { [weak session] index in
            session?.revealMatch(session?.search.select(index))
        }
    }

    private var shownVersion = -1
    private var shownIndex: Int?

    func reload() {
        guard let session else { return }
        let search = session.search
        // Progress-only updates change the status line, not the rows.
        if search.matchesVersion == shownVersion, search.currentIndex == shownIndex {
            list.setStatus(status(for: search))
            return
        }
        shownVersion = search.matchesVersion
        shownIndex = search.currentIndex
        let rows = search.matches.map {
            ListRow(title: $0.context, detail: "Page \(session.label(forPage: $0.pageIndex))")
        }
        list.update(rows, status: status(for: search), selected: search.currentIndex)
    }

    private func status(for search: DocumentSearch) -> String? {
        if search.query.isEmpty { return nil }
        if search.mode == .question { return questionStatus(for: search) }
        if search.isSearching {
            let current = search.matchesQuery == search.query && !search.matches.isEmpty
            return current ? "Searching… \(search.matches.count) found so far" : "Searching…"
        }
        if search.matches.isEmpty {
            let none = "No results for “\(search.query)”"
            return looksLikeQuestion(search.query) ? none + ". To ask it as a question instead, press ⌥⌘F." : none
        }
        let count = search.matches.count == 1 ? "1 result" : "\(search.matches.count) results"
        return search.isTruncated ? "\(count) (limit reached)" : count
    }

    /// Word search looks for the exact text; a typed question usually belongs in
    /// question search, which is only ever started on request (⌥⌘F).
    private func looksLikeQuestion(_ text: String) -> Bool {
        let words = text.lowercased().split(whereSeparator: \.isWhitespace)
        guard words.count >= 3 else { return text.hasSuffix("?") }
        let openers: Set<Substring> = ["who", "what", "when", "where", "why", "how", "which", "whose",
                                       "is", "are", "does", "do", "can", "list", "explain"]
        return text.hasSuffix("?") || openers.contains(words[0])
    }

    private func questionStatus(for search: DocumentSearch) -> String {
        if search.isSearching { return "Finding the answer…" }
        if search.questionFailed { return "Couldn’t get an answer. Press Return to try again." }
        switch search.matches.count {
        case 0: return "No passage answers this question."
        case 1: return "1 passage answers this question"
        case let count: return "\(count) passages answer this question"
        }
    }
}
