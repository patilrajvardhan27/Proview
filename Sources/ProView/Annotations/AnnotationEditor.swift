import AppKit
import PDFKit

/// Undoable changes to annotations.
final class AnnotationEditor {
    private let recorder: UndoRecorder

    init(recorder: UndoRecorder) {
        self.recorder = recorder
    }

    /// Answer lines aren't saved with the document, so changing them isn't an edit: no undo
    /// step and no "edited" mark, so closing a document you only asked about writes nothing.
    private func record(_ name: String, _ annotations: [PDFAnnotation],
                        change: @escaping () -> Void, inverse: @escaping () -> Void) {
        if !annotations.isEmpty, annotations.allSatisfy({ $0 is AnswerLineAnnotation }) {
            recorder.apply(change)
        } else {
            recorder.perform(name, change: change, inverse: inverse)
        }
    }

    func add(_ items: [(PDFAnnotation, PDFPage)], actionName: String) {
        guard !items.isEmpty else { return }
        record(actionName, items.map(\.0),
                         change: { items.forEach { annotation, page in page.addAnnotation(annotation) } },
                         inverse: { items.forEach { annotation, page in page.removeAnnotation(annotation) } })
    }

    func remove(_ annotation: PDFAnnotation) {
        guard let page = annotation.page else { return }
        record("Delete Annotation", [annotation],
                         change: { page.removeAnnotation(annotation) },
                         inverse: { page.addAnnotation(annotation) })
    }

    func move(_ annotation: PDFAnnotation, from old: CGRect, to new: CGRect) {
        guard old != new else { return }
        record("Move Annotation", [annotation],
                         change: { annotation.bounds = new },
                         inverse: { annotation.bounds = old })
    }

    func setColor(_ color: AnnotationColor, on annotation: PDFAnnotation) {
        let oldColor = annotation.color
        let oldFont = annotation.fontColor
        let isText = annotation.type == "FreeText"
        let isHighlight = annotation.type == "Highlight"
        let newColor = isHighlight ? color.color.withAlphaComponent(AnnotationFactory.highlightAlpha) : color.color
        record("Change Color", [annotation], change: {
            if isText { annotation.fontColor = color.textColor } else { annotation.color = newColor }
        }, inverse: {
            if isText { annotation.fontColor = oldFont } else { annotation.color = oldColor }
        })
    }

    func setText(_ text: String, on annotation: PDFAnnotation) {
        let oldText = annotation.contents
        let oldBounds = annotation.bounds
        let resizes = annotation.type == "FreeText"
        let newBounds = resizes
            ? AnnotationFactory.textBounds(for: text, at: CGPoint(x: oldBounds.minX, y: oldBounds.maxY))
            : oldBounds
        record("Edit Text", [annotation], change: {
            annotation.contents = text
            annotation.bounds = newBounds
        }, inverse: {
            annotation.contents = oldText
            annotation.bounds = oldBounds
        })
    }
}
