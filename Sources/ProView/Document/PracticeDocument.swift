import AppKit

/// The practice document that comes with the app (built by scripts/make-guide.swift).
enum PracticeDocument {
    static var url: URL? { Bundle.main.url(forResource: "Getting Started", withExtension: "pdf") }

    /// Opens an untitled copy, or brings the one already open forward.
    static func open() {
        guard let url else {
            NSSound.beep()
            return
        }
        let controller = NSDocumentController.shared
        if let existing = controller.document(for: url) {
            existing.showWindows()
            return
        }
        let document = ReaderDocument()
        do {
            try document.loadCopy(of: url)
        } catch {
            NSApp.presentError(error)
            return
        }
        controller.addDocument(document)
        document.makeWindowControllers()
        document.showWindows()
    }
}
