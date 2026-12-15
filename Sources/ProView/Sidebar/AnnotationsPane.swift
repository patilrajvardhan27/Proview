import PDFKit

/// Every editable annotation in the document, in page order.
final class AnnotationsPane: NSObject, SidebarContent {
    private let list = ListPane(emptyMessage: "No annotations. Use the markup tools in the toolbar.")
    private weak var session: ReaderSession?
    private var annotations: [PDFAnnotation] = []
    var view: NSView { list.view }

    init(session: ReaderSession) {
        self.session = session
        super.init()
        list.showTrack()
        list.onSelect = { [weak self] row in self?.reveal(row) }
        NotificationCenter.default.addObserver(self, selector: #selector(pageInViewChanged(_:)),
                                               name: ReaderSession.visiblePageDidChange, object: session)
        list.onDelete = { [weak self] row in
            guard let self, let session = self.session, session.canModify,
                  self.annotations.indices.contains(row) else { return }
            session.annotationEditor?.remove(self.annotations[row])
        }
    }

    func reload() {
        guard let session, let pdf = session.pdfView.document else {
            list.update([])
            return
        }
        annotations = (0..<pdf.pageCount).flatMap { index in
            pdf.page(at: index)?.annotations.filter(AnnotationFactory.isEditable) ?? []
        }
        let rows = annotations.map { annotation in
            let page = annotation.page.map { pdf.index(for: $0) } ?? 0
            return ListRow(title: summary(of: annotation), detail: "Page \(session.label(forPage: page))")
        }
        list.update(rows)
        markVisible()
    }

    func didShow() { markVisible() }

    @objc private func pageInViewChanged(_ notification: Notification) {
        guard list.view.window != nil else { return }
        markVisible()
    }

    /// Lights the track beside the markups on the pages on screen.
    private func markVisible() {
        guard let session, let pdf = session.pdfView.document else { return list.setActiveRows(nil) }
        let onScreen = Set(session.pdfView.visiblePages.map { pdf.index(for: $0) })
        let rows = annotations.indices.filter { annotations[$0].page.map { onScreen.contains(pdf.index(for: $0)) } ?? false }
        list.setActiveRows(rows.first.flatMap { first in rows.last.map { first...$0 } })
    }

    private func summary(of annotation: PDFAnnotation) -> String {
        let name = AnnotationFactory.displayName(for: annotation)
        if let text = annotation.contents?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            return "\(name): \(text)"
        }
        if annotation.type != "Ink", let page = annotation.page,
           let marked = page.selection(for: annotation.bounds)?.string, !marked.isEmpty {
            return "\(name): \(marked.replacingOccurrences(of: "\n", with: " "))"
        }
        return name
    }

    private func reveal(_ row: Int) {
        guard let session, annotations.indices.contains(row), let page = annotations[row].page else { return }
        session.pdfView.go(to: annotations[row].bounds, on: page)
        session.pdfView.interaction.select(annotations[row])
    }
}
