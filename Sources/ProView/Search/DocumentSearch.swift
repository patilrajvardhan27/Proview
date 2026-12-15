import AppKit
import PDFKit
import ReaderCore

/// How a query is matched: literal text, or passages that answer a question.
enum SearchMode: Int {
    case words, question

    /// Every window starts with plain word search, which only highlights matches
    /// on the page. Question search is chosen explicitly (⌥⌘F) and never remembered.
    static let initial = SearchMode.words

    /// Earlier versions remembered the last mode; forget it so ⌘F never sends text anywhere.
    static func forgetStoredMode() {
        UserDefaults.standard.removeObject(forKey: "searchMode")
    }
}

/// Incremental, cancellable full-text search that keeps the interface responsive.
/// Also holds the passages found by question search, so both share one results UI.
final class DocumentSearch {
    struct Match {
        let selection: PDFSelection
        let pageIndex: Int
        let context: String
    }

    private(set) var query = ""
    private(set) var matches: [Match] = [] {
        didSet { matchesVersion += 1 }
    }
    /// Changes whenever `matches` is replaced, so views redraw highlights only then.
    private(set) var matchesVersion = 0
    /// The query the current `matches` belong to (they lag `query` while a new search runs).
    private(set) var matchesQuery = ""
    private(set) var currentIndex: Int?
    private(set) var isSearching = false
    private(set) var isTruncated = false
    private(set) var mode: SearchMode = .words
    var onUpdate: () -> Void = {}

    private var task: Task<Void, Never>?
    private let pagesPerSlice = 8
    /// Pause after a keystroke before searching, so fast typing doesn't redraw every letter.
    private let typingPause: Duration = .milliseconds(120)
    /// Partial results of a long search are shown at most this often.
    private let publishInterval: Duration = .milliseconds(250)

    /// Searches for `text`. The previous results stay on screen until the new ones
    /// are ready and then are swapped in one step, so highlights never blink.
    func search(_ text: String, in pdf: PDFDocument?) {
        task?.cancel()
        task = nil
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let pdf, !trimmed.isEmpty else {
            reset()
            mode = .words
            query = ""
            onUpdate()
            return
        }
        if mode != .words { reset() }
        mode = .words
        query = trimmed
        isSearching = true
        onUpdate()
        task = Task { [weak self, typingPause, publishInterval, pagesPerSlice] in
            try? await Task.sleep(for: typingPause)
            guard !Task.isCancelled else { return }
            let clock = ContinuousClock()
            var lastPublished = clock.now
            var found: [Match] = []
            var truncated = false
            for index in 0..<pdf.pageCount {
                guard !Task.isCancelled else { return }
                truncated = Self.collect(trimmed, onPage: index, of: pdf, into: &found)
                if truncated { break }
                if index % pagesPerSlice == pagesPerSlice - 1 {
                    if clock.now - lastPublished >= publishInterval {
                        self?.publish(found, truncated: false, finished: false)
                        lastPublished = clock.now
                    }
                    // Sleeping (not just yielding) lets the run loop handle input between slices.
                    try? await Task.sleep(for: .milliseconds(1))
                }
            }
            guard !Task.isCancelled else { return }
            self?.publish(found, truncated: truncated, finished: true)
        }
    }

    private func publish(_ found: [Match], truncated: Bool, finished: Bool) {
        // Later batches of the same search only add matches, so keep the one the person stepped to.
        let keepsPosition = matchesQuery == query && currentIndex.map { found.indices.contains($0) } == true
        matches = found
        matchesQuery = query
        if !keepsPosition { currentIndex = nil }
        isTruncated = truncated
        isSearching = !finished
        onUpdate()
    }

    // MARK: Question results

    func beginQuestion(_ question: String) {
        cancel()
        mode = .question
        query = question
        isSearching = true
        onUpdate()
    }

    /// Publishes answers, ignoring results for a question that has since been replaced.
    func finishQuestion(_ question: String, matches found: [Match]) {
        guard mode == .question, query == question else { return }
        matches = found
        matchesQuery = question
        isSearching = false
        onUpdate()
    }

    func failQuestion(_ question: String) {
        guard mode == .question, query == question else { return }
        isSearching = false
        questionFailed = true
        onUpdate()
    }

    /// The last question ended in an error rather than an answer (or a lack of one).
    private(set) var questionFailed = false

    func cancel() {
        task?.cancel()
        task = nil
        reset()
    }

    private func reset() {
        if !matches.isEmpty { matches = [] }
        matchesQuery = ""
        currentIndex = nil
        isSearching = false
        isTruncated = false
        questionFailed = false
    }

    func clear() {
        cancel()
        query = ""
        onUpdate()
    }

    /// Advances to the next (or previous) match, wrapping around.
    func step(forward: Bool) -> Match? {
        guard !matches.isEmpty else { return nil }
        let count = matches.count
        let next = currentIndex.map { ($0 + (forward ? 1 : -1) + count) % count } ?? (forward ? 0 : count - 1)
        return select(next)
    }

    func select(_ index: Int) -> Match? {
        guard matches.indices.contains(index) else { return nil }
        currentIndex = index
        return matches[index]
    }

    /// Adds the matches on one page. Returns true once the match limit is reached.
    private static func collect(_ query: String, onPage index: Int, of pdf: PDFDocument,
                                into matches: inout [Match]) -> Bool {
        guard let page = pdf.page(at: index), let text = page.string else {
            return matches.count >= TextSearch.maximumMatches
        }
        let remaining = TextSearch.maximumMatches - matches.count
        for range in TextSearch.ranges(of: query, in: text, limit: remaining) {
            guard let selection = page.selection(for: range) else { continue }
            selection.color = .findHighlightColor
            matches.append(Match(selection: selection, pageIndex: index,
                                 context: TextSearch.context(for: range, in: text)))
        }
        return matches.count >= TextSearch.maximumMatches
    }
}
