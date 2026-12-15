import PDFKit

/// Search helpers shared by the toolbar, menus and sidebar.
extension ReaderSession {
    func runSearch(_ text: String) {
        search.search(text, in: pdfView.document)
    }

    /// Scrolls to and selects a search match.
    func revealMatch(_ match: DocumentSearch.Match?) {
        guard let match else {
            NSSound.beep()
            return
        }
        // No pop animation: the page scrolls to the match and selects it calmly.
        pdfView.setCurrentSelection(match.selection, animate: false)
        pdfView.go(to: match.selection)
        notify(.searchUpdated)
    }

    func stepSearch(forward: Bool) {
        revealMatch(search.step(forward: forward))
    }
}
