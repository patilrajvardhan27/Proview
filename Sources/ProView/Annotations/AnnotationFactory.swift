import AppKit
import PDFKit
import ReaderCore

/// Builds PDF annotations. All geometry is in page space.
enum AnnotationFactory {
    static let strokeWidth: CGFloat = 2
    static let highlightAlpha: CGFloat = 0.45
    static let noteSize = NSSize(width: 24, height: 24)
    static let textFont = NSFont.systemFont(ofSize: 13)
    static let maximumTextWidth: CGFloat = 320

    /// One markup annotation per page covered by `selection`, with a quad per line.
    static func markups(for selection: PDFSelection, subtype: PDFAnnotationSubtype,
                        color: AnnotationColor) -> [(PDFAnnotation, PDFPage)] {
        var linesByPage: [(PDFPage, [CGRect])] = []
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let rect = line.bounds(for: page)
                guard rect.width > 0, rect.height > 0 else { continue }
                if let index = linesByPage.firstIndex(where: { $0.0 === page }) {
                    linesByPage[index].1.append(rect)
                } else {
                    linesByPage.append((page, [rect]))
                }
            }
        }
        return linesByPage.map { page, rects in
            let bounds = rects.dropFirst().reduce(rects[0]) { $0.union($1) }
            let annotation = PDFAnnotation(bounds: bounds, forType: subtype, withProperties: nil)
            annotation.quadrilateralPoints = rects.flatMap { quad(for: $0, relativeTo: bounds.origin) }
            annotation.color = subtype == .highlight ? color.color.withAlphaComponent(highlightAlpha) : color.color
            return (annotation, page)
        }
    }

    static func note(at point: CGPoint, text: String, color: AnnotationColor) -> PDFAnnotation {
        let origin = CGPoint(x: point.x - noteSize.width / 2, y: point.y - noteSize.height / 2)
        let annotation = PDFAnnotation(bounds: CGRect(origin: origin, size: noteSize), forType: .text, withProperties: nil)
        annotation.iconType = .note
        annotation.contents = text
        annotation.color = color.color
        return annotation
    }

    static func textBox(at point: CGPoint, text: String, color: AnnotationColor) -> PDFAnnotation {
        let annotation = PDFAnnotation(bounds: textBounds(for: text, at: point), forType: .freeText, withProperties: nil)
        annotation.contents = text
        annotation.font = textFont
        annotation.fontColor = color.textColor
        annotation.color = .clear
        annotation.border = border(width: 0)
        return annotation
    }

    /// Bounds that fit `text`, anchored with its top-left corner at `point`.
    static func textBounds(for text: String, at point: CGPoint) -> CGRect {
        let measured = (text as NSString).boundingRect(
            with: NSSize(width: maximumTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: textFont])
        let size = NSSize(width: ceil(measured.width) + 12, height: ceil(measured.height) + 8)
        return CGRect(x: point.x, y: point.y - size.height, width: size.width, height: size.height)
    }

    // MARK: Answer lines

    /// Marks the "* answer" lines question search writes, so later ones stack above them.
    static let answerUserName = "ProView Answer"

    /// A plain, unhighlighted line of text across the bottom of `page`, above any answer lines
    /// already there, set in the document's own font, size and colour (taken from the text near
    /// `range`, the passage that answers). Long answers wrap onto more lines at that size.
    static func answerLine(_ text: String, on page: PDFPage, matching range: NSRange? = nil) -> PDFAnnotation {
        let box = page.bounds(for: .cropBox)
        let margin: CGFloat = 36
        let width = max(box.width - margin * 2, 100)
        let style = textStyle(on: page, near: range)
        // The page's own size, never shrunk to squeeze onto one line (tiny text looks blurry):
        // a long answer wraps onto more lines instead.
        let font = style.font.withSize(max(style.font.pointSize, 8))
        let height = answerHeight(text, font: font, width: width)
        let base = box.minY + CGFloat(AnswerPlacement.bottom(ink: inkRows(of: page), lineHeight: Int(ceil(height))))
        let stacked = page.annotations.filter { $0.userName == answerUserName }.map(\.bounds.maxY).max()
        let bottom = max(base, (stacked ?? base) + 2)
        // Whole points, so the line sits on the same pixel grid as the page's text.
        let frame = CGRect(x: (box.minX + margin).rounded(), y: bottom.rounded(), width: width.rounded(.down), height: height)
        let annotation = AnswerLineAnnotation(bounds: frame, forType: .freeText, withProperties: nil)
        annotation.contents = text
        annotation.font = font
        annotation.fontColor = style.color
        annotation.color = .clear
        annotation.border = border(width: 0)
        annotation.userName = answerUserName
        // Drawn by ReaderPDFView on screen; see AnswerLineAnnotation.
        annotation.shouldDisplay = false
        return annotation
    }

    /// Height of the answer box for `text` wrapped at `width`, matching how it is drawn.
    static func answerHeight(_ text: String, font: NSFont, width: CGFloat) -> CGFloat {
        let attributed = NSAttributedString(string: text, attributes: [.font: font])
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil,
                                                               CGSize(width: width - 8, height: .greatestFiniteMagnitude), nil)
        return ceil(size.height) + 6
    }

    /// The font and colour the page's text mostly uses near `range` (or on the whole page).
    /// Embedded subset names such as "ABCDEF+Georgia" are matched to the installed font when
    /// there is one; otherwise the font PDFKit loaded from the document is used as it is.
    static func textStyle(on page: PDFPage, near range: NSRange?) -> (font: NSFont, color: NSColor) {
        let fallback = (NSFont.systemFont(ofSize: 11), NSColor.black)
        let length = (page.string as NSString?)?.length ?? 0
        guard length > 0 else { return fallback }
        let sample = range.map { NSIntersectionRange($0, NSRange(location: 0, length: length)) }
            .flatMap { $0.length > 0 ? $0 : nil } ?? NSRange(location: 0, length: min(length, 4000))
        guard let text = page.selection(for: sample)?.attributedString, text.length > 0 else { return fallback }
        var fonts: [String: (font: NSFont, count: Int)] = [:]
        var colors: [NSColor: Int] = [:]
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, run, _ in
            if let font = attributes[.font] as? NSFont {
                let key = "\(font.fontName)|\(font.pointSize)"
                fonts[key] = (font, (fonts[key]?.count ?? 0) + run.length)
            }
            if let color = (attributes[.foregroundColor] as? NSColor)?.usingColorSpace(.sRGB) {
                colors[color, default: 0] += run.length
            }
        }
        guard let found = fonts.values.max(by: { $0.count < $1.count })?.font else { return fallback }
        var name = found.fontName
        if let plus = name.firstIndex(of: "+"), name.distance(from: name.startIndex, to: plus) == 6 {
            name = String(name[name.index(after: plus)...])
        }
        let size = min(max(found.pointSize.rounded(), 7), 14)
        let font = NSFont(name: name, size: size) ?? found.withSize(size)
        // Very light text (watermarks, grey captions) would make the answer hard to read.
        let color = colors.max(by: { $0.value < $1.value })?.key
        let readable = color.map { $0.brightnessComponent < 0.6 ? $0 : NSColor.black } ?? .black
        return (font, readable)
    }

    /// Runs `body` with every answer line marked visible, for writing or rendering the document
    /// outside the viewer (saving, printing, exporting), then hides them from PDFKit again.
    /// While open, answer lines are hidden so PDFKit doesn't draw its own soft copy on screen;
    /// `ReaderPDFView` draws them instead. Without this the saved file would mark them hidden.
    static func withAnswerLinesShown<T>(in document: PDFDocument?, _ body: () throws -> T) rethrows -> T {
        var shown: [PDFAnnotation] = []
        if let document {
            for index in 0..<document.pageCount {
                for annotation in document.page(at: index)?.annotations ?? []
                where annotation is AnswerLineAnnotation && !annotation.shouldDisplay {
                    annotation.shouldDisplay = true
                    shown.append(annotation)
                }
            }
        }
        defer { shown.forEach { $0.shouldDisplay = false } }
        return try body()
    }

    /// Runs `body` with every answer line taken off its page, for writing the document to a
    /// file: answer lines are shown while a document is open but never saved with it.
    static func withoutAnswerLines<T>(in document: PDFDocument?, _ body: () throws -> T) rethrows -> T {
        var removed: [(PDFAnnotation, PDFPage)] = []
        if let document {
            for index in 0..<document.pageCount {
                guard let page = document.page(at: index) else { continue }
                for annotation in page.annotations where annotation is AnswerLineAnnotation {
                    page.removeAnnotation(annotation)
                    removed.append((annotation, page))
                }
            }
        }
        defer { removed.forEach { annotation, page in page.addAnnotation(annotation) } }
        return try body()
    }

    /// Answer lines saved by ProView come back as plain text boxes when a file is opened;
    /// swaps them for `AnswerLineAnnotation`, which draws sharply at any zoom. The file is
    /// not marked as changed.
    static func adoptAnswerLines(in document: PDFDocument) {
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            for old in page.annotations where old.userName == answerUserName && !(old is AnswerLineAnnotation)
                && old.type == "FreeText" {
                // PDF text boxes don't keep their font reliably (PDFKit reads them back as
                // Helvetica), so the page's own style is worked out again, as when it was written.
                let style = textStyle(on: page, near: nil)
                let font = style.font.withSize(max(style.font.pointSize, 8))
                // Lines saved by earlier versions may be smaller; give the text the height it needs.
                var frame = old.bounds
                frame.size.height = max(frame.height, answerHeight(old.contents ?? "", font: font, width: frame.width))
                let new = AnswerLineAnnotation(bounds: frame, forType: .freeText, withProperties: nil)
                new.contents = old.contents
                new.font = font
                new.fontColor = style.color
                new.color = .clear
                new.border = border(width: 0)
                new.userName = answerUserName
                new.shouldDisplay = false
                page.removeAnnotation(old)
                page.addAnnotation(new)
            }
        }
    }

    /// Which point-high rows of the page have ink, bottom first, drawn without annotations
    /// (so earlier answer lines and markup don't count as a footer). Rotated pages report no
    /// ink, which keeps the line at the bottom edge.
    static func inkRows(of page: PDFPage) -> [Bool] {
        let box = page.bounds(for: .cropBox)
        let width = Int(ceil(box.width)), height = Int(ceil(box.height))
        // Very large pages (posters, plans) would need hundreds of megabytes here; they
        // just get the line at the bottom edge.
        guard page.rotation % 360 == 0, width > 0, height > 0, width * height <= 25_000_000,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let showed = page.displaysAnnotations
        page.displaysAnnotations = false
        page.draw(with: .cropBox, to: context)
        page.displaysAnnotations = showed
        // Bitmap rows run top to bottom; flip so index 0 is the bottom of the page.
        return (0..<height).map { fromBottom in
            let row = pixels + (height - 1 - fromBottom) * width
            return (0..<width).contains { row[$0] < 230 }
        }
    }

    static func shape(_ tool: AnnotationTool, in rect: CGRect, color: AnnotationColor) -> PDFAnnotation {
        let annotation = PDFAnnotation(bounds: rect, forType: tool == .oval ? .circle : .square, withProperties: nil)
        annotation.color = color.color
        annotation.border = border(width: strokeWidth)
        return annotation
    }

    /// An ink annotation whose bounds hug the stroke. Points are in page space.
    static func ink(points: [CGPoint], color: AnnotationColor) -> PDFAnnotation? {
        guard let first = points.first, points.count > 1 else { return nil }
        let xs = points.map(\.x), ys = points.map(\.y)
        let pad = strokeWidth * 2
        let bounds = CGRect(x: (xs.min() ?? 0) - pad, y: (ys.min() ?? 0) - pad,
                            width: (xs.max() ?? 0) - (xs.min() ?? 0) + pad * 2,
                            height: (ys.max() ?? 0) - (ys.min() ?? 0) + pad * 2)
        // Ink paths are expressed relative to the annotation's origin.
        let shift = { (p: CGPoint) in CGPoint(x: p.x - bounds.minX, y: p.y - bounds.minY) }
        let path = NSBezierPath()
        path.move(to: shift(first))
        points.dropFirst().forEach { path.line(to: shift($0)) }
        path.lineWidth = strokeWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round

        let annotation = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
        annotation.add(path)
        annotation.color = color.color
        annotation.border = border(width: strokeWidth)
        return annotation
    }

    /// Annotations this app lets people select, move, recolour and delete.
    static func isEditable(_ annotation: PDFAnnotation) -> Bool {
        guard let type = annotation.type else { return false }
        return !["Link", "Widget", "Popup"].contains(type)
    }

    static func isMovable(_ annotation: PDFAnnotation) -> Bool {
        isEditable(annotation) && !["Highlight", "Underline", "StrikeOut"].contains(annotation.type ?? "")
    }

    static func hasEditableText(_ annotation: PDFAnnotation) -> Bool {
        ["Text", "FreeText"].contains(annotation.type ?? "")
    }

    static func displayName(for annotation: PDFAnnotation) -> String {
        switch annotation.type ?? "" {
        case "Highlight": return "Highlight"
        case "Underline": return "Underline"
        case "StrikeOut": return "Strikethrough"
        case "Text": return "Note"
        case "FreeText": return annotation.userName == answerUserName ? "Answer" : "Text Box"
        case "Ink": return "Drawing"
        case "Square": return "Rectangle"
        case "Circle": return "Oval"
        case let other: return other.isEmpty ? "Annotation" : other
        }
    }

    // MARK: Helpers

    private static func quad(for rect: CGRect, relativeTo origin: CGPoint) -> [NSValue] {
        let r = rect.offsetBy(dx: -origin.x, dy: -origin.y)
        return [NSPoint(x: r.minX, y: r.maxY), NSPoint(x: r.maxX, y: r.maxY),
                NSPoint(x: r.minX, y: r.minY), NSPoint(x: r.maxX, y: r.minY)].map { NSValue(point: $0) }
    }

    private static func border(width: CGFloat) -> PDFBorder {
        let border = PDFBorder()
        border.lineWidth = width
        return border
    }
}

/// The answer line question search writes: shown while the document is open, drawn as vector
/// text with Core Text in the page's own font, and left out whenever the PDF is saved.
///
/// On screen, PDFKit draws annotations into a bitmap at a fixed resolution and enlarges it when
/// zoomed, so text looks soft next to the page's text. So while a document is open its answer
/// lines are hidden from PDFKit (`shouldDisplay` is false) and `ReaderPDFView` draws them with
/// the page content, at full resolution. They are made visible again whenever the document is
/// printed or exported as an image (`AnnotationFactory.withAnswerLinesShown`). They are never
/// written into the PDF file itself (`AnnotationFactory.withoutAnswerLines`). PDFKit calls `draw`
/// on its drawing threads, so nothing here is tied to the main actor.
nonisolated final class AnswerLineAnnotation: PDFAnnotation {
    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        guard drawText(in: context) else { return super.draw(with: box, in: context) }
    }

    /// Draws the answer in page space. Returns false when there is nothing to draw.
    @discardableResult
    func drawText(in context: CGContext) -> Bool {
        guard let text = contents, !text.isEmpty, let font else { return false }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: (fontColor ?? .black).cgColor, .paragraphStyle: style
        ])
        let area = bounds.insetBy(dx: 4, dy: 2)
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        let frame = CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: area, transform: nil), nil)
        context.saveGState()
        context.setShouldAntialias(true)
        context.textMatrix = .identity
        CTFrameDraw(frame, context)
        context.restoreGState()
        return true
    }
}
