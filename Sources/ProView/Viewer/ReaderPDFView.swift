import AppKit
import os
import PDFKit

/// PDFView that routes input through the annotation tools and enforces copy permissions.
final class ReaderPDFView: PDFView {
    let interaction = AnnotationInteraction()
    var canCopy: () -> Bool = { false }

    override init(frame: NSRect) {
        super.init(frame: frame)
        interaction.view = self
        autoScales = true
        displayMode = .singlePageContinuous
        displaysPageBreaks = true
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if !interaction.mouseDown(event) { super.mouseDown(with: event) }
    }

    override func mouseDragged(with event: NSEvent) {
        if !interaction.mouseDragged(event) { super.mouseDragged(with: event) }
    }

    override func mouseUp(with event: NSEvent) {
        guard !interaction.mouseUp(event) else { return }
        super.mouseUp(with: event)
        interaction.textSelectionEnded()
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let tool = interaction.tool
        if tool.isDrawing || tool.isPlacement { NSCursor.crosshair.set() }
    }

    override func keyDown(with event: NSEvent) {
        if !interaction.keyDown(event) { super.keyDown(with: event) }
    }

    /// The dashed outline around the selected annotation, as PDFKit's drawing threads need it.
    /// PDFKit draws page tiles off the main thread, so `drawPagePost` mustn't touch
    /// main-actor state (doing so stops the app). It reads this copy instead, which
    /// `refreshSelectionOutline()` updates on the main thread.
    private struct SelectionOutline: @unchecked Sendable {
        let page: ObjectIdentifier
        let rect: CGRect
        let color: CGColor
    }
    private let selectionOutline = OSAllocatedUnfairLock<SelectionOutline?>(initialState: nil)

    func refreshSelectionOutline() {
        let outline = interaction.selected.flatMap { annotation in
            annotation.page.map { page in
                SelectionOutline(page: ObjectIdentifier(page), rect: annotation.bounds.insetBy(dx: -3, dy: -3),
                                 color: NSColor.controlAccentColor.cgColor)
            }
        }
        selectionOutline.withLock { $0 = outline }
    }

    override func annotationsChanged(on page: PDFPage) {
        refreshSelectionOutline()
        super.annotationsChanged(on: page)
    }

    /// Also draws answer lines. PDFView's own version draws nothing (it is a hook for subclasses), so there is no
    /// `super` call: that would be a main-actor call from PDFKit's drawing thread.
    nonisolated override func drawPagePost(_ page: PDFPage, to context: CGContext) {
        // Answer lines are drawn here, with the page content at full resolution, rather than
        // by PDFKit, which draws annotations soft when zoomed; they are hidden from it (see AnswerLineAnnotation).
        for case let answer as AnswerLineAnnotation in page.annotations {
            answer.drawText(in: context)
        }
        guard let outline = selectionOutline.withLock({ $0 }), outline.page == ObjectIdentifier(page) else { return }
        context.saveGState()
        context.setStrokeColor(outline.color)
        context.setLineWidth(1)
        context.setLineDash(phase: 0, lengths: [4, 3])
        context.stroke(outline.rect)
        context.restoreGState()
    }

    /// Scales so the current page (or spread) fills the width of the view.
    func zoomToFitWidth() {
        guard let page = currentPage ?? document?.page(at: 0) else { return }
        let box = page.bounds(for: displayBox)
        let pageWidth = page.rotation % 180 == 0 ? box.width : box.height
        let columns: CGFloat = [.twoUp, .twoUpContinuous].contains(displayMode) ? 2 : 1
        let margins: CGFloat = 40
        let available = bounds.width - margins
        guard pageWidth > 0, available > 0 else { return }
        autoScales = false
        let scale = available / (pageWidth * columns)
        scaleFactor = min(max(scale, minScaleFactor), maxScaleFactor)
    }

    // MARK: Edit menu

    override func copy(_ sender: Any?) {
        guard canCopy() else {
            NSSound.beep()
            return
        }
        super.copy(sender)
    }

    @objc func delete(_ sender: Any?) {
        interaction.deleteSelection()
    }

    @objc func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(copy(_:)):
            return canCopy() && currentSelection != nil
        case #selector(delete(_:)):
            return interaction.hasSelection
        case #selector(selectAll(_:)):
            return document != nil && canCopy()
        default:
            return true
        }
    }
}
