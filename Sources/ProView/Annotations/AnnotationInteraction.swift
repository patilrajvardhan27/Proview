import AppKit
import PDFKit

/// Translates mouse and keyboard input on a PDF view into annotation edits.
final class AnnotationInteraction {
    weak var view: PDFView?
    var editor: AnnotationEditor?
    var canEdit: () -> Bool = { false }
    var onSelectionChange: () -> Void = {}
    var tool: AnnotationTool = .select {
        didSet { if tool != .select { selected = nil } }
    }
    var color: AnnotationColor = .yellow

    private(set) var selected: PDFAnnotation? {
        didSet {
            guard oldValue !== selected else { return }
            [oldValue?.page, selected?.page].compactMap { $0 }.forEach { view?.annotationsChanged(on: $0) }
            onSelectionChange()
        }
    }

    private enum Drag {
        case moving(PDFAnnotation, start: CGPoint, original: CGRect)
        case shape(PDFAnnotation, page: PDFPage, start: CGPoint)
        case ink(PDFAnnotation?, page: PDFPage, points: [CGPoint])
    }
    private var drag: Drag?
    private let minimumShapeSize: CGFloat = 4

    // MARK: Mouse

    /// Returns true when the event was consumed and must not reach PDFView.
    func mouseDown(_ event: NSEvent) -> Bool {
        guard canEdit(), let (page, point) = locate(event) else {
            selected = nil
            return false
        }
        switch tool {
        case .select:
            return select(at: point, on: page, clickCount: event.clickCount)
        case .highlight, .underline, .strikeOut:
            return false
        case .note, .text:
            place(tool, at: point, on: page)
            return true
        case .rectangle, .oval:
            let preview = AnnotationFactory.shape(tool, in: CGRect(origin: point, size: .zero), color: color)
            page.addAnnotation(preview)
            drag = .shape(preview, page: page, start: point)
            return true
        case .ink:
            drag = .ink(nil, page: page, points: [point])
            return true
        }
    }

    func mouseDragged(_ event: NSEvent) -> Bool {
        guard let drag, let view else { return false }
        let location = view.convert(event.locationInWindow, from: nil)
        switch drag {
        case let .moving(annotation, start, original):
            guard let page = annotation.page else { return true }
            let point = view.convert(location, to: page)
            annotation.bounds = keepOnPage(original.offsetBy(dx: point.x - start.x, dy: point.y - start.y), page: page)
            view.annotationsChanged(on: page)
        case let .shape(preview, page, start):
            preview.bounds = rect(from: start, to: clamp(view.convert(location, to: page), to: page))
            view.annotationsChanged(on: page)
        case let .ink(preview, page, points):
            let updated = points + [clamp(view.convert(location, to: page), to: page)]
            preview.map(page.removeAnnotation)
            let next = AnnotationFactory.ink(points: updated, color: color)
            next.map(page.addAnnotation)
            self.drag = .ink(next, page: page, points: updated)
        }
        return true
    }

    func mouseUp(_ event: NSEvent) -> Bool {
        guard let finished = drag else { return false }
        drag = nil
        switch finished {
        case let .moving(annotation, _, original):
            editor?.move(annotation, from: original, to: annotation.bounds)
        case let .shape(preview, page, _):
            page.removeAnnotation(preview)
            guard preview.bounds.width >= minimumShapeSize, preview.bounds.height >= minimumShapeSize else { break }
            editor?.add([(preview, page)], actionName: "Add \(tool.title)")
        case let .ink(preview, page, _):
            guard let preview else { break }
            page.removeAnnotation(preview)
            editor?.add([(preview, page)], actionName: "Add Drawing")
        }
        return true
    }

    /// Called after PDFView finishes a text selection; applies markup tools.
    func textSelectionEnded() {
        guard canEdit(), let subtype = tool.markupSubtype, let view,
              let selection = view.currentSelection, !(selection.string ?? "").isEmpty else { return }
        let items = AnnotationFactory.markups(for: selection, subtype: subtype, color: color)
        editor?.add(items, actionName: "Add \(tool.title)")
        view.clearSelection()
    }

    // MARK: Keyboard and commands

    func keyDown(_ event: NSEvent) -> Bool {
        guard selected != nil, let key = event.charactersIgnoringModifiers?.unicodeScalars.first else { return false }
        switch Int(key.value) {
        case 0x7F, NSDeleteFunctionKey:
            deleteSelection()
            return true
        case 0x1B:
            selected = nil
            return true
        default:
            return false
        }
    }

    var hasSelection: Bool { selected != nil }

    func deleteSelection() {
        guard canEdit(), let annotation = selected else { return }
        selected = nil
        editor?.remove(annotation)
    }

    func recolorSelection() {
        guard canEdit(), let annotation = selected else { return }
        editor?.setColor(color, on: annotation)
    }

    func select(_ annotation: PDFAnnotation?) {
        selected = annotation.flatMap { AnnotationFactory.isEditable($0) ? $0 : nil }
    }

    // MARK: Helpers

    private func select(at point: CGPoint, on page: PDFPage, clickCount: Int) -> Bool {
        // Answer lines are hidden from PDFKit (ReaderPDFView draws them), so its hit test skips them.
        let answer = page.annotations.last { $0 is AnswerLineAnnotation && $0.bounds.contains(point) }
        guard let hit = page.annotation(at: point) ?? answer, AnnotationFactory.isEditable(hit) else {
            selected = nil
            return false
        }
        selected = hit
        if clickCount == 2, AnnotationFactory.hasEditableText(hit) {
            editText(of: hit)
            return true
        }
        guard AnnotationFactory.isMovable(hit) else { return false }
        drag = .moving(hit, start: point, original: hit.bounds)
        return true
    }

    private func place(_ tool: AnnotationTool, at point: CGPoint, on page: PDFPage) {
        let color = self.color
        Task {
            let title = tool == .note ? "Add Note" : "Add Text Box"
            guard let text = await Prompts.text(title, multiline: true, confirm: "Add", in: view?.window),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  page.document != nil else { return }
            let annotation = tool == .note
                ? AnnotationFactory.note(at: point, text: text, color: color)
                : AnnotationFactory.textBox(at: point, text: text, color: color)
            editor?.add([(annotation, page)], actionName: title)
        }
    }

    private func editText(of annotation: PDFAnnotation) {
        Task {
            guard let text = await Prompts.text("Edit Text", initial: annotation.contents ?? "", multiline: true,
                                                confirm: "Save", in: view?.window),
                  annotation.page != nil, text != annotation.contents else { return }
            editor?.setText(text, on: annotation)
        }
    }

    private func locate(_ event: NSEvent) -> (PDFPage, CGPoint)? {
        guard let view else { return nil }
        let location = view.convert(event.locationInWindow, from: nil)
        guard let page = view.page(for: location, nearest: false) else { return nil }
        return (page, view.convert(location, to: page))
    }

    private func clamp(_ point: CGPoint, to page: PDFPage) -> CGPoint {
        let box = page.bounds(for: .cropBox)
        return CGPoint(x: min(max(point.x, box.minX), box.maxX), y: min(max(point.y, box.minY), box.maxY))
    }

    /// Slides a dragged annotation back so it stays on the page; one dropped off the
    /// edge would be invisible and impossible to click again.
    private func keepOnPage(_ rect: CGRect, page: PDFPage) -> CGRect {
        let box = page.bounds(for: .cropBox)
        var result = rect
        if result.width <= box.width { result.origin.x = min(max(result.minX, box.minX), box.maxX - result.width) }
        if result.height <= box.height { result.origin.y = min(max(result.minY, box.minY), box.maxY - result.height) }
        return result
    }

    /// Forgets the selection once its annotation is no longer on a page (for example after Undo).
    func dropRemovedSelection() {
        if let annotation = selected, annotation.page == nil { selected = nil }
    }

    private func rect(from a: CGPoint, to b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }
}
