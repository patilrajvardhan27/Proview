import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Writes derived files (images, text, page extracts, encrypted copies) chosen by the person.
enum ExportService {
    /// Asks where to save and writes `data` atomically. Returns false if cancelled.
    @discardableResult
    static func save(_ data: Data, name: String, type: UTType, in window: NSWindow?) async throws -> Bool {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        guard let url = await panel.chooseURL(in: window) else { return false }
        try data.write(to: url, options: [.atomic])
        return true
    }

    static func pageImage(_ page: PDFPage, name: String, in window: NSWindow?) async throws {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        let accessory = ImageFormatAccessory(panel: panel)
        guard let url = await panel.chooseURL(in: window) else { return }
        guard let data = accessory.format.render(page) else { throw ReaderError.writeFailed }
        try data.write(to: url, options: [.atomic])
    }

    static func text(of pdf: PDFDocument) throws -> Data {
        guard let data = (pdf.string ?? "").data(using: .utf8) else { throw ReaderError.writeFailed }
        return data
    }

    /// A new document containing copies of the given zero-based pages.
    static func extract(_ indices: [Int], from pdf: PDFDocument) throws -> Data {
        let output = PDFDocument()
        let pages = AnnotationFactory.withoutAnswerLines(in: pdf) { PageEditor.copies(of: indices.compactMap(pdf.page(at:))) }
        pages.enumerated().forEach { output.insert($1, at: $0) }
        guard output.pageCount > 0, let data = output.dataRepresentation() else { throw ReaderError.writeFailed }
        return data
    }

    static func encrypted(_ pdf: PDFDocument, password: String) throws -> Data {
        let options = DocumentAccess.encryptionOptions(password: password)
        guard let data = AnnotationFactory.withoutAnswerLines(in: pdf, { pdf.dataRepresentation(options: options) }) else {
            throw ReaderError.writeFailed
        }
        return data
    }
}
