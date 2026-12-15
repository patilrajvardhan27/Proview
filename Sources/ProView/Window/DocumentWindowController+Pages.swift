import AppKit
import PDFKit
import ReaderCore
import UniformTypeIdentifiers

/// Page structure commands and owner unlocking.
extension DocumentWindowController {
    private var currentPage: PDFPage? { pdfView.currentPage }

    @objc func rotatePageLeft(_ sender: Any?) { rotate(by: -90) }
    @objc func rotatePageRight(_ sender: Any?) { rotate(by: 90) }

    private func rotate(by degrees: Int) {
        guard session.canModify, let page = currentPage else { return }
        session.pageEditor?.rotate(page, by: degrees)
    }

    @objc func deleteCurrentPage(_ sender: Any?) {
        guard session.canModify else { return }
        let index = session.currentPageIndex
        run { [self] in
            let label = session.label(forPage: index)
            guard await Prompts.confirm("Delete page \(label)?", "You can undo this with Edit ▸ Undo.",
                                        confirm: "Delete", in: window) else { return }
            try session.pageEditor?.delete(at: index)
        }
    }

    @objc func insertBlankPage(_ sender: Any?) {
        guard session.canModify else { return }
        session.pageEditor?.insertBlankPage(after: session.currentPageIndex)
    }

    @objc func movePageUp(_ sender: Any?) { movePage(by: -1) }
    @objc func movePageDown(_ sender: Any?) { movePage(by: 1) }

    private func movePage(by offset: Int) {
        guard session.canModify else { return }
        let index = session.currentPageIndex
        session.pageEditor?.move(from: index, to: index + offset)
        session.goToPage(index + offset)
    }

    @objc func insertPagesFromFile(_ sender: Any?) {
        guard session.canModify else { return }
        let target = session.currentPageIndex + 1
        run { [self] in
            let panel = NSOpenPanel()
            panel.allowedContentTypes = DocumentLoader.readableTypes.compactMap { UTType($0) }
            panel.allowsMultipleSelection = false
            panel.message = "Choose a PDF or Word document to insert after the current page."
            guard let url = await panel.chooseURL(in: window) else { return }
            let source = try await openSourceDocument(at: url)
            let pages = PageEditor.copies(of: (0..<source.pageCount).compactMap(source.page(at:)))
            session.pageEditor?.insert(pages, at: target, actionName: "Insert Pages")
        }
    }

    /// Loads (converting if needed), validates and unlocks a document used as a page source.
    private func openSourceDocument(at url: URL) async throws -> PDFDocument {
        let source = try DocumentLoader.load(url)
        if source.isLocked {
            guard let password = await Prompts.password("“\(url.lastPathComponent)” is protected.",
                                                        "Enter its password to insert its pages.",
                                                        confirming: false, in: window) else {
                throw CancellationError()
            }
            guard source.unlock(withPassword: password) else { throw ReaderError.wrongPassword }
        }
        guard !source.isEncrypted || source.allowsDocumentAssembly else { throw ReaderError.protectedDocument }
        return source
    }

    @objc func unlockForEditing(_ sender: Any?) {
        guard session.canRequestOwnerAccess, let document = readerDocument else { return }
        run { [self] in
            guard let password = await Prompts.password("Unlock for Editing",
                                                        "Enter the owner password to allow changes to this document.",
                                                        confirming: false, in: window) else { return }
            guard document.unlock(with: password), session.canModify else { throw ReaderError.wrongPassword }
            session.notify(.documentLoaded)
        }
    }
}
