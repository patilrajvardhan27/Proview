import AppKit
import SwiftUI

/// Hosts a SwiftUI window whose whole surface accepts documents dropped from Finder.
/// AppKit's dragging pasteboard is used directly because reading file URLs from it is what
/// extends the sandbox to the dropped files.
///
/// Not generic over its content: a generic subclass crashes the Swift 6.3 optimizer (in its deinit).
final class DocumentDropView: NSHostingView<AnyView> {
    private let outline = CAShapeLayer()

    convenience init(content: some View) {
        self.init(rootView: AnyView(content))
    }

    required init(rootView: AnyView) {
        super.init(rootView: rootView)
        // The window keeps the size its controller gives it, rather than growing to the
        // content's largest size.
        sizingOptions = []
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
        outline.fillColor = Theme.blue.withAlphaComponent(0.08).cgColor
        outline.strokeColor = Theme.blue.cgColor
        outline.lineWidth = 3
        outline.zPosition = 100
        outline.isHidden = true
        layer?.addSublayer(outline)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        outline.frame = bounds
        outline.path = CGPath(roundedRect: bounds.insetBy(dx: 7, dy: 7), cornerWidth: 12, cornerHeight: 12, transform: nil)
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard !DroppedDocuments.urls(on: sender.draggingPasteboard).isEmpty else { return [] }
        outline.isHidden = false
        return .copy
    }

    override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation { outline.isHidden ? [] : .copy }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) { outline.isHidden = true }

    override func draggingEnded(_ sender: any NSDraggingInfo) { outline.isHidden = true }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let urls = DroppedDocuments.urls(on: sender.draggingPasteboard)
        urls.forEach(NSDocumentController.shared.open(_:))
        return !urls.isEmpty
    }
}

enum DroppedDocuments {
    /// The files on a pasteboard that ProView can open; anything else is ignored.
    static func urls(on pasteboard: NSPasteboard) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: DocumentLoader.readableTypes
        ]
        return pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
    }
}
