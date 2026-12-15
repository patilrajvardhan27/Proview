import AppKit
import PDFKit
import ReaderCore

/// Reading position and bookmarks persisted between launches.
extension ReaderSession {
    func toggleBookmark() {
        bookmarks.toggle(currentPageIndex)
        saveState()
        notify(.bookmarksChanged)
    }

    func removeBookmark(_ page: Int) {
        guard bookmarks.contains(page) else { return }
        bookmarks.toggle(page)
        saveState()
        notify(.bookmarksChanged)
    }

    var isCurrentPageBookmarked: Bool { bookmarks.contains(currentPageIndex) }

    func saveState() {
        guard !isRestoringState, let url = document?.stateURL, pageCount > 0 else { return }
        DocumentStateStore.shared.save(DocumentState(lastPage: currentPageIndex, bookmarks: bookmarks), for: url)
    }

    func restoreState() {
        guard let url = document?.stateURL, pageCount > 0 else {
            bookmarks = BookmarkSet()
            isRestoringState = false
            return
        }
        let state = DocumentStateStore.shared.state(for: url)
        bookmarks = state.bookmarks
        bookmarks.clamp(toPageCount: pageCount)
        let page = min(max(state.lastPage, 0), pageCount - 1)
        let returnsToPage = AppPreferences.restoresPosition
        // Defer until the view has laid out, otherwise PDFView ignores the request.
        DispatchQueue.main.async { [weak self] in
            if page > 0, returnsToPage { self?.goToPage(page) }
            self?.isRestoringState = false
        }
    }
}

// MARK: - PDFViewDelegate

extension ReaderSession: PDFViewDelegate {
    func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
        LinkGuard.open(url, from: sender.window)
    }

    func pdfViewOpenPDF(_ sender: PDFView, forRemoteGoToAction action: PDFActionRemoteGoTo) {
        LinkGuard.blockRemoteDocument(in: sender.window)
    }

    func pdfViewPerformPrint(_ sender: PDFView) {
        document?.printDocument(nil)
    }

    func pdfViewPerformGo(toPage sender: PDFView) {
        NSApp.sendAction(#selector(DocumentWindowController.goToPage(_:)), to: nil, from: sender)
    }

    func pdfViewPerformFind(_ sender: PDFView) {
        NSApp.sendAction(#selector(DocumentWindowController.findWords(_:)), to: nil, from: sender)
    }
}
