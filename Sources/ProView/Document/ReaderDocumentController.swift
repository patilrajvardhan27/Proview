import AppKit
import ReaderCore

/// Opens word-processing files as converted, untitled PDF documents.
/// Must be created before anything else touches `NSDocumentController.shared`.
final class ReaderDocumentController: NSDocumentController {
    override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument {
        guard let format = ConvertibleFormat.format(forTypeIdentifier: typeName) else {
            return try super.makeDocument(withContentsOf: url, ofType: typeName)
        }
        let document = ReaderDocument()
        try document.loadConverted(from: url, format: format)
        noteNewRecentDocumentURL(url)
        return document
    }

    /// Re-opening a source file brings its converted window forward instead of converting again.
    override func document(for url: URL) -> NSDocument? {
        super.document(for: url) ?? documents.first {
            guard let document = $0 as? ReaderDocument, document.fileURL == nil else { return false }
            return document.sourceURL?.standardizedFileURL == url.standardizedFileURL
        }
    }
}

extension NSDocumentController {
    /// Opens a document window for `url`, showing any error.
    func open(_ url: URL) {
        openDocument(withContentsOf: url, display: true) { _, _, error in
            if let error { NSApp.presentError(error) }
        }
    }
}
