import AppKit

/// Annotation tool, colour and deletion commands.
extension DocumentWindowController {
    @objc func selectAnnotationTool(_ sender: NSMenuItem) {
        guard let tool = AnnotationTool(rawValue: sender.tag) else { return }
        session.tool = tool
    }

    @objc func selectAnnotationColor(_ sender: NSMenuItem) {
        guard let color = AnnotationColor(rawValue: sender.tag) else { return }
        session.color = color
    }

    @objc func deleteSelectedAnnotation(_ sender: Any?) {
        pdfView.interaction.deleteSelection()
    }
}
