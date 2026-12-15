import AppKit
import PDFKit

/// Describes a structural page change so dependants (bookmarks, search) can follow it.
enum PageChange {
    case inserted(at: Int, count: Int)
    case removed(at: Int)
    case moved(from: Int, to: Int)
    case rotated
}

/// Undoable page operations: rotate, insert, delete, reorder.
final class PageEditor {
    private let recorder: UndoRecorder
    private let document: () -> PDFDocument?
    var onChange: (PageChange) -> Void = { _ in }

    init(recorder: UndoRecorder, document: @escaping () -> PDFDocument?) {
        self.recorder = recorder
        self.document = document
    }

    func rotate(_ page: PDFPage, by degrees: Int) {
        let original = page.rotation
        let rotated = ((original + degrees) % 360 + 360) % 360
        recorder.perform(degrees < 0 ? "Rotate Left" : "Rotate Right",
                         change: { page.rotation = rotated; self.onChange(.rotated) },
                         inverse: { page.rotation = original; self.onChange(.rotated) })
    }

    func delete(at index: Int) throws {
        guard let pdf = document(), let page = pdf.page(at: index) else { return }
        guard pdf.pageCount > 1 else { throw ReaderError.lastPage }
        recorder.perform("Delete Page", change: {
            pdf.removePage(at: index)
            self.onChange(.removed(at: index))
        }, inverse: {
            pdf.insert(page, at: index)
            self.onChange(.inserted(at: index, count: 1))
        })
    }

    /// Inserts pages (which must not belong to another document) starting at `index`.
    func insert(_ pages: [PDFPage], at index: Int, actionName: String) {
        guard let pdf = document(), !pages.isEmpty else { return }
        let target = min(max(index, 0), pdf.pageCount)
        recorder.perform(actionName, change: {
            pages.enumerated().forEach { offset, page in pdf.insert(page, at: target + offset) }
            self.onChange(.inserted(at: target, count: pages.count))
        }, inverse: {
            for _ in pages { pdf.removePage(at: target); self.onChange(.removed(at: target)) }
        })
    }

    func insertBlankPage(after index: Int) {
        guard let pdf = document() else { return }
        let page = PDFPage()
        let size = pdf.page(at: index)?.bounds(for: .mediaBox) ?? CGRect(x: 0, y: 0, width: 612, height: 792)
        page.setBounds(CGRect(origin: .zero, size: size.size), for: .mediaBox)
        insert([page], at: index + 1, actionName: "Insert Blank Page")
    }

    /// Moves a page to a new index. (PDFDocument.exchangePage raises an
    /// Objective-C exception on some documents, so remove + insert is used instead.)
    func move(from source: Int, to destination: Int) {
        guard let pdf = document(), source != destination,
              (0..<pdf.pageCount).contains(source), (0..<pdf.pageCount).contains(destination) else { return }
        let relocate = { (from: Int, to: Int) in
            guard let page = pdf.page(at: from) else { return }
            pdf.removePage(at: from)
            pdf.insert(page, at: to)
            self.onChange(.moved(from: from, to: to))
        }
        recorder.perform("Move Page",
                         change: { relocate(source, destination) },
                         inverse: { relocate(destination, source) })
    }

    /// Independent copies of pages from another document, safe to insert here.
    static func copies(of pages: [PDFPage]) -> [PDFPage] {
        pages.compactMap { $0.copy() as? PDFPage }
    }
}
