import AppKit

/// Lays out styled text on fixed-size pages and draws them into a PDF.
/// Text is drawn as real glyphs, so the result stays searchable and selectable.
enum TextPDFRenderer {
    struct PageSetup {
        var paperSize: NSSize
        var margins: NSEdgeInsets

        var contentSize: NSSize {
            NSSize(width: paperSize.width - margins.left - margins.right,
                   height: paperSize.height - margins.top - margins.bottom)
        }

        /// US Letter in regions that use it, A4 elsewhere; one-inch margins.
        static var standard: PageSetup {
            let letterRegions: Set<String> = ["US", "CA", "MX", "PH", "CL", "CO", "VE", "PR"]
            let usesLetter = letterRegions.contains(Locale.current.region?.identifier ?? "US")
            let size = usesLetter ? NSSize(width: 612, height: 792) : NSSize(width: 595, height: 842)
            return PageSetup(paperSize: size, margins: NSEdgeInsets(top: 72, left: 72, bottom: 72, right: 72))
        }

        /// The same margins on different paper, kept within a third of each side.
        func resized(to size: NSSize) -> PageSetup {
            let horizontal = size.width / 3, vertical = size.height / 3
            return PageSetup(paperSize: size,
                             margins: NSEdgeInsets(top: min(margins.top, vertical), left: min(margins.left, horizontal),
                                                   bottom: min(margins.bottom, vertical),
                                                   right: min(margins.right, horizontal)))
        }

        /// The document's own page setup when it is present and sensible.
        static func from(_ attributes: [NSAttributedString.DocumentAttributeKey: Any]) -> PageSetup {
            var setup = standard
            if let size = (attributes[.paperSize] as? NSValue)?.sizeValue,
               (144...5000).contains(size.width), (144...5000).contains(size.height) {
                setup.paperSize = size
            }
            func margin(_ key: NSAttributedString.DocumentAttributeKey, limit: CGFloat) -> CGFloat? {
                guard let value = (attributes[key] as? NSNumber).map({ CGFloat($0.doubleValue) }),
                      value >= 0, value <= limit else { return nil }
                return value
            }
            let horizontal = setup.paperSize.width / 3, vertical = setup.paperSize.height / 3
            setup.margins = NSEdgeInsets(top: margin(.topMargin, limit: vertical) ?? setup.margins.top,
                                         left: margin(.leftMargin, limit: horizontal) ?? setup.margins.left,
                                         bottom: margin(.bottomMargin, limit: vertical) ?? setup.margins.bottom,
                                         right: margin(.rightMargin, limit: horizontal) ?? setup.margins.right)
            return setup
        }
    }

    /// Hard cap so pathological input cannot produce an unbounded document.
    static let maximumPages = 10_000

    static func render(_ text: NSAttributedString, setup: PageSetup) throws -> Data {
        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let containers = paginate(layout, contentSize: setup.contentSize).filter {
            !isOverflowOfEmptyLines(layout.glyphRange(for: $0), layout: layout, text: storage)
        }

        let output = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: setup.paperSize)
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw ReaderError.writeFailed
        }
        let origin = CGPoint(x: setup.margins.left, y: setup.margins.top)
        for container in containers {
            context.beginPDFPage(nil)
            // TextKit draws top-down, so flip the PDF's bottom-up coordinate space.
            context.translateBy(x: 0, y: setup.paperSize.height)
            context.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            let glyphs = layout.glyphRange(for: container)
            layout.drawBackground(forGlyphRange: glyphs, at: origin)
            layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
            NSGraphicsContext.restoreGraphicsState()
            context.endPDFPage()
        }
        context.closePDF()
        return output as Data
    }

    /// A page holding nothing but empty paragraphs that spilled over from the
    /// previous page (typically because a picture moved to the next page) prints
    /// as a blank sheet; leave it out. Deliberate page breaks and table cells stay.
    private static func isOverflowOfEmptyLines(_ glyphs: NSRange, layout: NSLayoutManager, text: NSTextStorage) -> Bool {
        let characters = layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        guard characters.length > 0, characters.location > 0 else { return false }
        let string = text.string as NSString
        for index in characters.location..<NSMaxRange(characters) {
            let unit = string.character(at: index)
            guard unit == 0x0A || unit == 0x0D || unit == 0x2029 || unit == 0x20 || unit == 0x09 else { return false }
        }
        var hasTable = false
        text.enumerateAttribute(.paragraphStyle, in: characters) { value, _, stop in
            if let style = value as? NSParagraphStyle, !style.textBlocks.isEmpty { hasTable = true; stop.pointee = true }
        }
        return !hasTable
    }

    /// Adds page-sized containers until all text is laid out.
    private static func paginate(_ layout: NSLayoutManager, contentSize: NSSize) -> [NSTextContainer] {
        var containers: [NSTextContainer] = []
        repeat {
            let container = NSTextContainer(size: contentSize)
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            containers.append(container)
            let range = layout.glyphRange(for: container)
            // A container that takes nothing means the remaining content can never fit; stop.
            if range.length == 0, containers.count > 1 { break }
            if range.upperBound >= layout.numberOfGlyphs { break }
        } while containers.count < maximumPages
        return containers
    }
}
