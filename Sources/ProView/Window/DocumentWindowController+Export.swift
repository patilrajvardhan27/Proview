import AppKit
import PDFKit
import ReaderCore
import UniformTypeIdentifiers

/// Export, information and read-aloud commands.
extension DocumentWindowController {
    private var baseName: String {
        ((readerDocument?.displayName ?? "Document") as NSString).deletingPathExtension
    }

    @objc func showDocumentInfo(_ sender: Any?) {
        guard let pdf = session.pdf, !pdf.isLocked, let window else { return }
        DocumentInfoSheet.present(for: pdf, fileURL: readerDocument?.stateURL,
                                  convertedFrom: readerDocument?.sourceFormat?.displayName, in: window)
    }

    @objc func exportPageImage(_ sender: Any?) {
        guard session.canCopy, let page = pdfView.currentPage else { return }
        let name = "\(baseName) – Page \(session.label(forPage: session.currentPageIndex))"
        run { [self] in try await ExportService.pageImage(page, name: name, in: window) }
    }

    @objc func exportText(_ sender: Any?) {
        guard session.canCopy, let pdf = session.pdf else { return }
        run { [self] in
            try await ExportService.save(try ExportService.text(of: pdf), name: baseName + ".txt",
                                         type: .plainText, in: window)
        }
    }

    @objc func extractPages(_ sender: Any?) {
        guard session.canModify, let pdf = session.pdf else { return }
        let current = session.currentPageIndex + 1
        run { [self] in
            guard let input = await Prompts.text("Extract Pages",
                                                 "Enter pages and ranges, for example 1-3, 5, 8-.",
                                                 initial: "\(current)", confirm: "Extract", in: window) else { return }
            let indices = try PageRangeParser.parse(input, pageCount: pdf.pageCount)
            let data = try ExportService.extract(indices, from: pdf)
            try await ExportService.save(data, name: baseName + " (Extract).pdf", type: .pdf, in: window)
        }
    }

    @objc func exportWithPassword(_ sender: Any?) {
        guard session.canModify, let pdf = session.pdf else { return }
        run { [self] in
            guard let password = await Prompts.password("Export with Password",
                                                        "The exported copy will require this password to open.",
                                                        confirming: true, in: window) else { return }
            let data = try ExportService.encrypted(pdf, password: password)
            try await ExportService.save(data, name: baseName + " (Protected).pdf", type: .pdf, in: window)
        }
    }

    // MARK: Read aloud

    @objc func readAloud(_ sender: Any?) {
        guard session.canSpeak else { return }
        let selected = pdfView.currentSelection?.string ?? ""
        let text = selected.isEmpty ? (pdfView.currentPage?.string ?? "") : selected
        SpeechReader.shared.speak(text)
    }

    @objc func stopReading(_ sender: Any?) {
        SpeechReader.shared.stop()
    }
}
