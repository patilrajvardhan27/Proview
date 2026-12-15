import AppKit
import ImageIO
import ReaderCore

/// Puts the pictures of a .docx back into the text the system importer produced
/// (it drops them), at the paragraph and position where Word shows them.
enum WordPictureEmbedder {
    /// Upper bound on image bytes read from one document.
    static let maximumTotalImageBytes = 256 * 1024 * 1024
    /// Longest edge, in pixels, an embedded picture is decoded at.
    static let maximumPixelSize = 4_096

    /// Returns how many pictures were placed.
    @discardableResult
    static func embed(into text: NSMutableAttributedString, docx data: Data, contentSize: NSSize) -> Int {
        guard text.length > 0,
              let archive = try? ZipArchive(data: data),
              let body = try? WordPictureReader.read(docx: archive),
              !body.pictures.isEmpty else { return 0 }

        let string = text.string as NSString
        var ranges: [NSRange] = []
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length),
                                   options: [.byParagraphs, .substringNotRequired]) { _, range, _, _ in
            ranges.append(range)
        }
        let alignment = WordPictureReader.align(body.paragraphs, to: ranges.map { string.substring(with: $0) })

        // Work out every location first, then insert from the end so earlier ranges stay valid.
        var placements: [(location: Int, order: Int, picture: WordPicture)] = []
        for (order, picture) in body.pictures.enumerated() {
            let location: Int
            if alignment.indices.contains(picture.paragraphIndex), let index = alignment[picture.paragraphIndex] {
                let range = ranges[index]
                location = range.location + min(max(picture.offset, 0), range.length)
            } else {
                location = string.length
            }
            placements.append((location, order, picture))
        }
        placements.sort { ($0.location, $0.order) > ($1.location, $1.order) }

        let images = ImageCache(archive: archive)
        var placed = 0
        text.beginEditing()
        for placement in placements {
            let attributes = text.attributes(at: min(placement.location, text.length - 1), effectiveRange: nil)
            let paragraph = attributes[.paragraphStyle] as? NSParagraphStyle ?? .default
            let available = availableSize(in: contentSize, paragraph: paragraph)
            guard let image = images.picture(placement.picture, fitting: available) else { continue }

            let attachment = NSTextAttachment()
            attachment.image = image
            attachment.bounds = CGRect(origin: .zero, size: image.size)
            let piece = NSMutableAttributedString(attachment: attachment)
            var kept: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraph]
            if let font = attributes[.font] { kept[.font] = font }
            piece.addAttributes(kept, range: NSRange(location: 0, length: piece.length))
            text.insert(piece, at: placement.location)
            relaxLineHeight(in: text, around: placement.location)
            placed += 1
        }
        text.endEditing()
        return placed
    }

    /// Room for a picture: the text column, or one column of a table cell, and
    /// a little less than a page tall so it always fits on a page of its own.
    private static func availableSize(in content: NSSize, paragraph: NSParagraphStyle) -> NSSize {
        var width = content.width
        if let cell = paragraph.textBlocks.last as? NSTextTableBlock {
            let columns = max(1, cell.table.numberOfColumns)
            width = content.width / CGFloat(columns) - 12
        } else {
            width -= paragraph.headIndent + max(0, -paragraph.tailIndent)
        }
        return NSSize(width: max(width, 24), height: max(content.height - 36, 24))
    }

    /// A paragraph with an exact line height would clip the picture; let it grow.
    private static func relaxLineHeight(in text: NSMutableAttributedString, around location: Int) {
        let range = (text.string as NSString).paragraphRange(for: NSRange(location: location, length: 0))
        text.enumerateAttribute(.paragraphStyle, in: range) { value, subrange, _ in
            guard let style = value as? NSParagraphStyle, style.maximumLineHeight > 0 || style.lineHeightMultiple > 0,
                  let copy = style.mutableCopy() as? NSMutableParagraphStyle else { return }
            copy.maximumLineHeight = 0
            copy.minimumLineHeight = 0
            copy.lineHeightMultiple = 0
            text.addAttribute(.paragraphStyle, value: copy, range: subrange)
        }
    }
}

// MARK: - Decoding

/// Decodes each media file once, within a total byte budget.
private final class ImageCache {
    private let archive: ZipArchive
    private var sources: [String: CGImageSource?] = [:]
    private var bytesRead = 0

    init(archive: ZipArchive) { self.archive = archive }

    /// The picture drawn as Word shows it, scaled down to fit `available`.
    /// Pictures that cannot be decoded (for example EMF) become a neutral placeholder.
    func picture(_ picture: WordPicture, fitting available: NSSize) -> NSImage? {
        let decoded = source(for: picture.mediaPath).flatMap { decode($0, picture: picture) }
        var size = NSSize(width: picture.width ?? 0, height: picture.height ?? 0)
        if size.width <= 0 || size.height <= 0 {
            guard let decoded else { return nil }
            size = decoded.naturalSize
        }
        let radians = picture.rotation * .pi / 180
        let bounds = rotatedBounds(size, radians: radians)
        let scale = min(1, available.width / bounds.width, available.height / bounds.height)
        guard scale.isFinite, scale > 0 else { return nil }
        let frame = NSSize(width: (bounds.width * scale).rounded(.down), height: (bounds.height * scale).rounded(.down))
        let drawn = NSSize(width: size.width * scale, height: size.height * scale)
        guard frame.width >= 1, frame.height >= 1 else { return nil }

        let image = NSImage(size: frame, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            context.translateBy(x: rect.midX, y: rect.midY)
            // Word rotates clockwise; Core Graphics turns counterclockwise in this space.
            context.rotate(by: -radians)
            context.scaleBy(x: picture.flipsHorizontally ? -1 : 1, y: picture.flipsVertically ? -1 : 1)
            let target = CGRect(x: -drawn.width / 2, y: -drawn.height / 2, width: drawn.width, height: drawn.height)
            if let cgImage = decoded?.image {
                context.interpolationQuality = .high
                context.draw(cgImage, in: target)
            } else {
                Self.drawPlaceholder(in: target, context: context)
            }
            context.restoreGState()
            return true
        }
        image.accessibilityDescription = "Picture"
        return image
    }

    private func source(for path: String) -> CGImageSource? {
        if let cached = sources[path] { return cached }
        var result: CGImageSource?
        if let declared = archive.declaredSize(of: path),
           bytesRead + declared <= WordPictureEmbedder.maximumTotalImageBytes,
           let data = try? archive.contents(of: path) {
            bytesRead += data.count
            // Type hints are not trusted; ImageIO identifies the format from the bytes.
            result = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        }
        sources[path] = result
        return result
    }

    private struct Decoded {
        let image: CGImage
        /// Size at the image's own resolution, in points.
        let naturalSize: NSSize
    }

    private func decode(_ source: CGImageSource, picture: WordPicture) -> Decoded? {
        guard CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: WordPictureEmbedder.maximumPixelSize
        ]
        guard var image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let width = CGFloat(image.width), height = CGFloat(image.height)
        let crop = CGRect(x: width * picture.cropLeft, y: height * picture.cropTop,
                          width: width * (1 - picture.cropLeft - picture.cropRight),
                          height: height * (1 - picture.cropTop - picture.cropBottom)).integral
        if crop.size != CGSize(width: width, height: height), crop.width >= 1, crop.height >= 1,
           let cropped = image.cropping(to: crop) {
            image = cropped
        }

        var natural = NSSize(width: image.width, height: image.height)
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        if let dpi = properties?[kCGImagePropertyDPIWidth] as? Double, dpi >= 36, dpi <= 2400 {
            natural.width *= 72 / dpi
            natural.height *= 72 / dpi
        } else {
            natural.width *= 0.75 // 96 dpi, Word's default
            natural.height *= 0.75
        }
        return Decoded(image: image, naturalSize: natural)
    }

    private func rotatedBounds(_ size: NSSize, radians: Double) -> NSSize {
        let c = abs(cos(radians)), s = abs(sin(radians))
        return NSSize(width: size.width * c + size.height * s, height: size.width * s + size.height * c)
    }

    /// A quiet frame with a photo symbol, so missing pictures are noticed but don't shout.
    private static func drawPlaceholder(in rect: CGRect, context: CGContext) {
        let frame = rect.insetBy(dx: 0.5, dy: 0.5)
        let path = CGPath(roundedRect: frame, cornerWidth: min(8, frame.width / 4),
                          cornerHeight: min(8, frame.height / 4), transform: nil)
        context.addPath(path)
        context.setFillColor(CGColor(gray: 0.96, alpha: 1))
        context.fillPath()
        context.addPath(path)
        context.setStrokeColor(CGColor(gray: 0.82, alpha: 1))
        context.setLineWidth(1)
        context.strokePath()

        let side = min(rect.width, rect.height) * 0.3
        guard side >= 8,
              let symbol = NSImage(systemSymbolName: "photo", accessibilityDescription: "Picture not available")?
                .withSymbolConfiguration(.init(pointSize: side, weight: .light)
                    .applying(.init(paletteColors: [NSColor(white: 0.62, alpha: 1)]))) else { return }
        let size = symbol.size
        let origin = CGPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2)
        symbol.draw(in: CGRect(origin: origin, size: size))
    }
}
