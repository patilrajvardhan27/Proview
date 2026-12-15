import AppKit
import PDFKit

/// Presents document properties (metadata, security, size) in a sheet.
enum DocumentInfoSheet {
    static func rows(for pdf: PDFDocument, fileURL: URL?, convertedFrom: String? = nil) -> [(String, String)] {
        let attributes = pdf.documentAttributes ?? [:]
        func text(_ key: PDFDocumentAttribute) -> String? {
            if let date = attributes[key] as? Date {
                return date.formatted(date: .abbreviated, time: .shortened)
            }
            if let list = attributes[key] as? [String] { return list.joined(separator: ", ") }
            return (attributes[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        var rows: [(String, String?)] = [
            ("Title", text(.titleAttribute)),
            ("Author", text(.authorAttribute)),
            ("Subject", text(.subjectAttribute)),
            ("Keywords", text(.keywordsAttribute)),
            ("Created", text(.creationDateAttribute)),
            ("Modified", text(.modificationDateAttribute)),
            ("Creator", text(.creatorAttribute)),
            ("Producer", text(.producerAttribute)),
            ("Pages", "\(pdf.pageCount)"),
            ("PDF Version", "\(pdf.majorVersion).\(pdf.minorVersion)"),
            ("Encrypted", pdf.isEncrypted ? "Yes" : "No"),
            ("Converted From", convertedFrom)
        ]
        if pdf.isEncrypted {
            rows.append(("Printing", allowed(pdf.allowsPrinting)))
            rows.append(("Copying", allowed(pdf.allowsCopying)))
            rows.append(("Commenting", allowed(pdf.allowsCommenting)))
            rows.append(("Changes", allowed(pdf.allowsDocumentChanges)))
        }
        if let size = try? fileURL?.resourceValues(forKeys: [.fileSizeKey]).fileSize {
            rows.append(("File Size", ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)))
        }
        return rows.compactMap { key, value in value.map { (key, $0) } }
    }

    static func present(for pdf: PDFDocument, fileURL: URL?, convertedFrom: String?, in window: NSWindow) {
        let grid = NSGridView(views: rows(for: pdf, fileURL: fileURL, convertedFrom: convertedFrom).map { key, value in
            let name = NSTextField(labelWithString: key + ":")
            name.alignment = .right
            name.textColor = .secondaryLabelColor
            let detail = NSTextField(labelWithString: value)
            detail.isSelectable = true
            detail.lineBreakMode = .byTruncatingMiddle
            detail.preferredMaxLayoutWidth = 320
            return [name, detail]
        })
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 6
        grid.columnSpacing = 10

        let sheet = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 440, height: 10),
                            styleMask: [.titled, .docModalWindow], backing: .buffered, defer: true)
        let close = NSButton(title: "Done", target: nil, action: nil)
        close.keyEquivalent = "\r"
        close.target = SheetCloser.shared
        close.action = #selector(SheetCloser.close(_:))
        let stack = NSStackView(views: [grid, close])
        stack.orientation = .vertical
        stack.alignment = .trailing
        stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
        if let content = sheet.contentView { stack.pin(to: content) }
        window.beginSheet(sheet)
    }

    private static func allowed(_ value: Bool) -> String { value ? "Allowed" : "Not Allowed" }
}

/// Ends whichever sheet contains the clicked button.
final class SheetCloser: NSObject {
    static let shared = SheetCloser()

    @objc func close(_ sender: NSButton) {
        guard let sheet = sender.window, let parent = sheet.sheetParent else { return }
        parent.endSheet(sheet)
    }
}
