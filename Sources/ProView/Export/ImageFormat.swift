import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Raster formats offered when exporting a page as an image.
enum ImageFormat: Int, CaseIterable {
    case png, jpeg, tiff

    var title: String {
        switch self {
        case .png: return "PNG"
        case .jpeg: return "JPEG"
        case .tiff: return "TIFF"
        }
    }

    var contentType: UTType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .tiff: return .tiff
        }
    }

    private var fileType: NSBitmapImageRep.FileType {
        switch self {
        case .png: return .png
        case .jpeg: return .jpeg
        case .tiff: return .tiff
        }
    }

    /// Largest edge, in pixels, of an exported image; bounds memory use.
    static let maximumPixelEdge: CGFloat = 8000

    /// Renders `page` (including annotations and rotation) at `scale` × its point size.
    func render(_ page: PDFPage, scale: CGFloat = 2) -> Data? {
        let box = page.bounds(for: .cropBox)
        let points = page.rotation % 180 == 0 ? box.size : NSSize(width: box.height, height: box.width)
        guard points.width > 0, points.height > 0 else { return nil }
        let factor = min(scale, Self.maximumPixelEdge / max(points.width, points.height))
        let pixels = NSSize(width: floor(points.width * factor), height: floor(points.height * factor))
        let image = AnnotationFactory.withAnswerLinesShown(in: page.document) { page.thumbnail(of: pixels, for: .cropBox) }

        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(pixels.width),
                                            pixelsHigh: Int(pixels.height), bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                            bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        bitmap.size = pixels
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(origin: .zero, size: pixels).fill()
        image.draw(in: NSRect(origin: .zero, size: pixels))
        NSGraphicsContext.restoreGraphicsState()

        let properties: [NSBitmapImageRep.PropertyKey: Any] = self == .jpeg ? [.compressionFactor: 0.9] : [:]
        return bitmap.representation(using: fileType, properties: properties)
    }
}

/// Format picker shown inside the save panel; keeps the file extension in step.
final class ImageFormatAccessory: NSObject {
    let view: NSView
    private let popup = NSPopUpButton()
    private weak var panel: NSSavePanel?

    var format: ImageFormat { ImageFormat(rawValue: popup.indexOfSelectedItem) ?? .png }

    init(panel: NSSavePanel) {
        self.panel = panel
        popup.addItems(withTitles: ImageFormat.allCases.map(\.title))
        let label = NSTextField(labelWithString: "Format:")
        let stack = NSStackView(views: [label, popup])
        stack.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        view = stack
        super.init()
        popup.target = self
        popup.action = #selector(formatChanged(_:))
        panel.allowedContentTypes = [ImageFormat.png.contentType]
        panel.accessoryView = view
    }

    @objc private func formatChanged(_ sender: Any?) {
        panel?.allowedContentTypes = [format.contentType]
    }
}
