import AppKit
import PDFKit
import ReaderCore

/// Paging, history, zoom, bookmarks and search commands.
extension DocumentWindowController {
    var pdfView: ReaderPDFView { session.pdfView }

    @objc func showPreviousPage(_ sender: Any?) { pdfView.goToPreviousPage(sender) }
    @objc func showNextPage(_ sender: Any?) { pdfView.goToNextPage(sender) }
    @objc func showFirstPage(_ sender: Any?) { pdfView.goToFirstPage(sender) }
    @objc func showLastPage(_ sender: Any?) { pdfView.goToLastPage(sender) }
    @objc func navigateBack(_ sender: Any?) { pdfView.goBack(sender) }
    @objc func navigateForward(_ sender: Any?) { pdfView.goForward(sender) }

    @objc func goToPage(_ sender: Any?) {
        let count = session.pageCount
        guard count > 0 else { return }
        Task {
            guard let input = await Prompts.text("Go to Page", "Enter a page number (1–\(count)) or page label.",
                                                 initial: session.label(forPage: session.currentPageIndex),
                                                 confirm: "Go", in: window) else { return }
            goToPage(matching: input)
        }
    }

    func goToPage(matching input: String) {
        let count = session.pageCount
        guard let index = PageLookup.index(for: input, pageCount: count, label: { [session] in
            session.pdfView.document?.page(at: $0)?.label
        }) else {
            NSSound.beep()
            return
        }
        session.goToPage(index)
    }

    @objc func toggleBookmark(_ sender: Any?) {
        guard session.pageCount > 0 else { return }
        session.toggleBookmark()
    }

    // MARK: Zoom

    @objc func zoomInDocument(_ sender: Any?) { pdfView.zoomIn(sender) }
    @objc func zoomOutDocument(_ sender: Any?) { pdfView.zoomOut(sender) }

    @objc func zoomToActualSize(_ sender: Any?) {
        pdfView.autoScales = false
        pdfView.scaleFactor = 1
    }

    @objc func zoomToFit(_ sender: Any?) {
        pdfView.autoScales = true
    }

    @objc func zoomToFitWidth(_ sender: Any?) {
        pdfView.zoomToFitWidth()
    }

    // MARK: Search

    @objc func focusSearch(_ sender: Any?) {
        toolbarController?.searchItem?.beginSearchInteraction()
    }

    @objc func findNextMatch(_ sender: Any?) { session.stepSearch(forward: true) }
    @objc func findPreviousMatch(_ sender: Any?) { session.stepSearch(forward: false) }

    func search(for text: String) {
        session.runSearch(text)
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        SearchHistory.shared.noteWordSearch(text, in: readerDocument?.displayName ?? "Document")
        split.isSidebarCollapsed = false
        if split.sidebar.current != .search { split.sidebar.show(.search) }
    }
}
