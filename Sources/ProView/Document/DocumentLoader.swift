import AppKit
import PDFKit
import ReaderCore

/// Turns a file on disk into a PDFDocument, converting word-processing formats.
enum DocumentLoader {
    static let pdfType = "com.adobe.pdf"

    /// Type identifiers the app can open.
    static var readableTypes: [String] { [pdfType] + ConvertibleFormat.allCases.map(\.typeIdentifier) }

    /// Loads a PDF, or converts a supported document; the format is taken from
    /// `typeName` when known, otherwise from the file extension.
    static func load(_ url: URL, typeName: String? = nil) throws -> PDFDocument {
        let format = typeName.flatMap(ConvertibleFormat.format(forTypeIdentifier:))
            ?? (typeName == pdfType ? nil : ConvertibleFormat.format(forExtension: url.pathExtension))
        if let format { return try convert(url, format: format) }
        let data = try PDFFileValidator.loadData(from: url)
        guard let document = PDFDocument(data: data), document.pageCount > 0 || document.isLocked else {
            throw ReaderError.unreadable
        }
        return document
    }

    /// Imports the document with an explicit type (never guessing, never HTML)
    /// and renders it to PDF pages.
    static func convert(_ url: URL, format: ConvertibleFormat) throws -> PDFDocument {
        let data = try format.loadData(from: url)
        var attributes: NSDictionary?
        let text: NSMutableAttributedString
        do {
            text = try NSMutableAttributedString(data: data, options: [.documentType: format.documentType],
                                                 documentAttributes: &attributes)
        } catch {
            throw ReaderError.unreadable
        }
        let documentAttributes = attributes as? [NSAttributedString.DocumentAttributeKey: Any] ?? [:]
        var setup = TextPDFRenderer.PageSetup.from(documentAttributes)
        if let paper = AppPreferences.wordPaper.size { setup = setup.resized(to: paper) }
        // The system importer drops Word pictures; read them from the package instead.
        if format == .docx, AppPreferences.includesWordPictures {
            WordPictureEmbedder.embed(into: text, docx: data, contentSize: setup.contentSize)
        }
        let pdfData = try TextPDFRenderer.render(text, setup: setup)
        guard let document = PDFDocument(data: pdfData), document.pageCount > 0 else {
            throw ReaderError.unreadable
        }
        copyMetadata(from: documentAttributes, to: document, fallbackTitle: url.deletingPathExtension().lastPathComponent)
        return document
    }

    private static func copyMetadata(from source: [NSAttributedString.DocumentAttributeKey: Any],
                                     to document: PDFDocument, fallbackTitle: String) {
        var metadata = document.documentAttributes ?? [:]
        metadata[PDFDocumentAttribute.titleAttribute] = (source[.title] as? String) ?? fallbackTitle
        if let author = source[.author] as? String { metadata[PDFDocumentAttribute.authorAttribute] = author }
        if let subject = source[.subject] as? String { metadata[PDFDocumentAttribute.subjectAttribute] = subject }
        if let created = source[.creationTime] as? Date { metadata[PDFDocumentAttribute.creationDateAttribute] = created }
        document.documentAttributes = metadata
    }
}

extension ConvertibleFormat {
    var documentType: NSAttributedString.DocumentType {
        switch self {
        case .docx: return .officeOpenXML
        case .doc: return .docFormat
        case .odt: return .openDocument
        case .rtf: return .rtf
        }
    }
}
