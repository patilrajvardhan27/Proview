import AppKit

/// Bookmarked pages with a short preview of their text.
final class BookmarksPane: SidebarContent {
    private let list = ListPane(emptyMessage: "No bookmarks. Choose Go ▸ Add Bookmark.")
    private weak var session: ReaderSession?
    private var pages: [Int] = []
    var view: NSView { list.view }

    init(session: ReaderSession) {
        self.session = session
        list.onSelect = { [weak self] row in
            guard let self, self.pages.indices.contains(row) else { return }
            self.session?.goToPage(self.pages[row])
        }
        list.onDelete = { [weak self] row in
            guard let self, self.pages.indices.contains(row) else { return }
            self.session?.removeBookmark(self.pages[row])
        }
    }

    func reload() {
        guard let session else { return }
        pages = session.bookmarks.pages.filter { $0 < session.pageCount }
        let rows = pages.map { index in
            ListRow(title: "Page \(session.label(forPage: index))", detail: preview(of: index))
        }
        list.update(rows)
    }

    private func preview(of index: Int) -> String {
        let text = session?.pdfView.document?.page(at: index)?.string ?? ""
        return String(text.prefix(200))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
