import AppKit
import PDFKit
import ReaderCore

/// The NSDocument backing one open PDF. Name is fixed for the Info.plist registration.
/// Word-processing files are converted on open and behave as new, unsaved PDFs,
/// so the original file is never overwritten.
@objc(ReaderDocument)
final class ReaderDocument: NSDocument {
    nonisolated static let pdfType = "com.adobe.pdf"

    private(set) var pdf: PDFDocument?
    private(set) var access = DocumentAccess()
    /// The file a converted document came from, and its format.
    private(set) var sourceURL: URL?
    private(set) var sourceFormat: ConvertibleFormat?
    /// Called after the content is replaced, e.g. by Revert.
    var onContentReplaced: (() -> Void)?

    nonisolated override class var autosavesInPlace: Bool { true }

    nonisolated override class var readableTypes: [String] {
        [pdfType] + ConvertibleFormat.allCases.map(\.typeIdentifier)
    }

    nonisolated override class var writableTypes: [String] { [pdfType] }

    nonisolated override class func isNativeType(_ type: String) -> Bool { type == pdfType }

    /// Guarantees `read(from:ofType:)` runs on the main thread.
    nonisolated override class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { false }

    override func makeWindowControllers() {
        addWindowController(DocumentWindowController())
    }

    // MARK: Reading

    nonisolated override func read(from url: URL, ofType typeName: String) throws {
        try MainActor.assumeIsolated {
            let document = try DocumentLoader.load(url, typeName: typeName)
            pdf = document
            access = DocumentAccess(requiresPasswordToOpen: document.isLocked)
        }
    }

    /// Fills an untitled document with a converted copy of `url`.
    func loadConverted(from url: URL, format: ConvertibleFormat) throws {
        pdf = try DocumentLoader.convert(url, format: format)
        access = DocumentAccess()
        sourceURL = url
        sourceFormat = format
        fileType = Self.pdfType
    }

    /// Fills an untitled document with a PDF that must stay as it is (the practice document,
    /// which lives inside the app), so changes are kept only if the person saves a copy.
    func loadCopy(of url: URL) throws {
        pdf = try DocumentLoader.load(url, typeName: Self.pdfType)
        access = DocumentAccess()
        sourceURL = url
        fileType = Self.pdfType
    }

    /// Where reading position and bookmarks are remembered.
    var stateURL: URL? { fileURL ?? sourceURL }

    /// Until it is saved as a PDF, a converted document is named after its source.
    override var displayName: String! {
        get {
            guard fileURL == nil, let sourceURL else { return super.displayName }
            return sourceURL.deletingPathExtension().lastPathComponent
        }
        set { super.displayName = newValue }
    }

    override func revert(toContentsOf url: URL, ofType typeName: String) throws {
        try super.revert(toContentsOf: url, ofType: typeName)
        onContentReplaced?()
    }

    func unlock(with password: String) -> Bool {
        guard let pdf else { return false }
        return access.unlock(pdf, with: password)
    }

    /// The window's usual subtitle: what the document was converted from, if anything.
    var windowSubtitle: String {
        sourceFormat.flatMap { fileURL == nil ? "Converted from \($0.displayName)" : nil } ?? ""
    }

    // MARK: Writing

    override func data(ofType typeName: String) throws -> Data {
        guard let pdf else { throw ReaderError.unreadable }
        guard access.canModify(pdf) else { throw ReaderError.protectedDocument }
        let options = access.writeOptions(for: pdf)
        // Answer lines are shown while open but never saved (Save, autosave, Export as PDF).
        guard let data = AnnotationFactory.withoutAnswerLines(in: pdf, { pdf.dataRepresentation(options: options) }) else {
            throw ReaderError.writeFailed
        }
        return data
    }

    // MARK: Printing

    override func printOperation(withSettings printSettings: [NSPrintInfo.AttributeKey: Any]) throws -> NSPrintOperation {
        guard let pdf, access.canPrint(pdf) else { throw ReaderError.printingNotAllowed }
        let info = printInfo
        info.dictionary().addEntries(from: printSettings)
        guard let operation = printable(pdf).printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true) else {
            throw ReaderError.printingNotAllowed
        }
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        return operation
    }
}

// MARK: - Printing answer lines

extension ReaderDocument {
    /// Printing runs after this returns, while answer lines are hidden from PDFKit on screen,
    /// so a document with answer lines is printed from a copy where they are visible.
    fileprivate func printable(_ pdf: PDFDocument) -> PDFDocument {
        guard (0..<pdf.pageCount).contains(where: { pdf.page(at: $0)?.annotations.contains { $0 is AnswerLineAnnotation } ?? false }),
              let data = AnnotationFactory.withAnswerLinesShown(in: pdf, { pdf.dataRepresentation() }),
              let copy = PDFDocument(data: data), !copy.isLocked else { return pdf }
        return copy
    }
}

// MARK: - Validation

extension ReaderDocument {
    /// Saving, duplicating or exporting a restricted document would strip its protection.
    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        let writeActions: [Selector] = [
            #selector(save(_:)), #selector(saveAs(_:)), #selector(saveTo(_:)), #selector(duplicate(_:)),
            #selector(revertToSaved(_:))
        ]
        if let action = item.action, writeActions.contains(action) {
            guard let pdf, access.canModify(pdf) else { return false }
        }
        if item.action == #selector(printDocument(_:)) || item.action == #selector(runPageLayout(_:)) {
            guard let pdf, access.canPrint(pdf) else { return false }
        }
        return super.validateUserInterfaceItem(item)
    }
}
