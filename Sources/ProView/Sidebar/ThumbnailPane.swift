import PDFKit

/// Page thumbnails that track and drive the main view.
final class ThumbnailPane: SidebarContent {
    private let thumbnails = PDFThumbnailView()
    private weak var session: ReaderSession?

    var view: NSView { thumbnails }

    init(session: ReaderSession) {
        self.session = session
        thumbnails.thumbnailSize = NSSize(width: 120, height: 150)
        thumbnails.backgroundColor = .clear
        thumbnails.allowsDragging = false
        thumbnails.allowsMultipleSelection = false
    }

    func reload() {
        // Re-assigning the view forces thumbnails to be regenerated after page edits.
        thumbnails.pdfView = nil
        thumbnails.pdfView = session?.pdfView
    }
}
