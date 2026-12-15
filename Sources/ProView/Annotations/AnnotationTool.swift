import AppKit
import PDFKit

/// The active tool determines what a click or drag on a page does.
enum AnnotationTool: Int, CaseIterable {
    case select, highlight, underline, strikeOut, note, text, ink, rectangle, oval

    var title: String {
        switch self {
        case .select: return "Select"
        case .highlight: return "Highlight"
        case .underline: return "Underline"
        case .strikeOut: return "Strikethrough"
        case .note: return "Note"
        case .text: return "Text Box"
        case .ink: return "Draw"
        case .rectangle: return "Rectangle"
        case .oval: return "Oval"
        }
    }

    var symbolName: String {
        switch self {
        case .select: return "cursorarrow"
        case .highlight: return "highlighter"
        case .underline: return "underline"
        case .strikeOut: return "strikethrough"
        case .note: return "note.text"
        case .text: return "character.textbox"
        case .ink: return "scribble"
        case .rectangle: return "rectangle"
        case .oval: return "circle"
        }
    }

    var image: NSImage { .symbol(symbolName, title) }
    var toolbarImage: NSImage { .toolbarSymbol(symbolName, title) }

    /// Tools that turn a text selection into markup.
    var markupSubtype: PDFAnnotationSubtype? {
        switch self {
        case .highlight: return .highlight
        case .underline: return .underline
        case .strikeOut: return .strikeOut
        default: return nil
        }
    }

    /// Tools that create an annotation by dragging on the page.
    var isDrawing: Bool { [.ink, .rectangle, .oval].contains(self) }

    /// Tools that place an annotation with a single click.
    var isPlacement: Bool { [.note, .text].contains(self) }
}

/// Colours offered for new and selected annotations.
enum AnnotationColor: Int, CaseIterable {
    case yellow, green, blue, pink, red, black

    var title: String {
        switch self {
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .blue: return "Blue"
        case .pink: return "Pink"
        case .red: return "Red"
        case .black: return "Black"
        }
    }

    var color: NSColor {
        switch self {
        case .yellow: return NSColor(srgbRed: 1.0, green: 0.86, blue: 0.2, alpha: 1)
        case .green: return NSColor(srgbRed: 0.42, green: 0.85, blue: 0.4, alpha: 1)
        case .blue: return NSColor(srgbRed: 0.35, green: 0.62, blue: 1.0, alpha: 1)
        case .pink: return NSColor(srgbRed: 1.0, green: 0.5, blue: 0.75, alpha: 1)
        case .red: return NSColor(srgbRed: 0.92, green: 0.25, blue: 0.2, alpha: 1)
        case .black: return NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)
        }
    }

    /// Light colours are unreadable as text, so text boxes fall back to black.
    var textColor: NSColor { self == .yellow ? AnnotationColor.black.color : color }

    /// A round swatch for menus.
    var swatch: NSImage {
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            self.color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
        image.accessibilityDescription = title
        return image
    }
}
