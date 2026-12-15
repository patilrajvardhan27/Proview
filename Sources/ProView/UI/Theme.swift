import AppKit
import SwiftUI

/// ProView's blue-and-white look, shared by the reader and settings windows.
enum Theme {
    /// The brand blue (#2563EB): selection, primary buttons, toolbar glyphs.
    static let blue = NSColor(srgbRed: 0.145, green: 0.388, blue: 0.922, alpha: 1)
    /// A pale blue (#EEF3FE) for selected rows and soft panels.
    static let blueSoft = NSColor(srgbRed: 0.933, green: 0.953, blue: 0.996, alpha: 1)
    /// The window around the sidebar and page cards (#EAEFF7): a shade deeper, so they stand out.
    static let chrome = NSColor(srgbRed: 0.918, green: 0.937, blue: 0.969, alpha: 1)
    /// The reader's backdrop behind pages (#F3F6FB): white with a hint of blue.
    static let canvas = NSColor(srgbRed: 0.953, green: 0.965, blue: 0.984, alpha: 1)

    /// Light (white) appearance everywhere, so the theme reads the same on every Mac.
    static func apply(to app: NSApplication) {
        app.appearance = NSAppearance(named: .aqua)
    }
}

extension Color {
    static let brand = Color(nsColor: Theme.blue)
    static let brandSoft = Color(nsColor: Theme.blueSoft)
}

/// A rounded, softly bevelled panel: 12pt corners, a hairline blue border, a faint white
/// highlight along the top edge and a soft shadow. Subviews go in `contentView`, which clips
/// to the rounded corners. `isFlat` drops the chrome (for slideshows and full screen).
final class ThemedCardView: NSView {
    let contentView = NSView()
    private let highlight = CAGradientLayer()
    private static let radius: CGFloat = 12

    var isFlat = false {
        didSet { applyStyle() }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        contentView.wantsLayer = true
        contentView.layer?.masksToBounds = true
        contentView.layer?.cornerCurve = .continuous
        contentView.pin(to: self)
        // The bevel: light catching the top edge, fading out within a few points.
        highlight.colors = [NSColor.white.withAlphaComponent(0.9).cgColor, NSColor.white.withAlphaComponent(0).cgColor]
        highlight.startPoint = CGPoint(x: 0.5, y: 1)
        highlight.endPoint = CGPoint(x: 0.5, y: 0)
        highlight.zPosition = 10
        contentView.layer?.addSublayer(highlight)
        applyStyle()
    }

    required init?(coder: NSCoder) { nil }

    var fillColor: NSColor = .white {
        didSet { applyStyle() }
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        highlight.frame = CGRect(x: 0, y: contentView.bounds.height - 3, width: contentView.bounds.width, height: 3)
        layer?.shadowPath = isFlat ? nil
            : CGPath(roundedRect: bounds, cornerWidth: Self.radius, cornerHeight: Self.radius, transform: nil)
        CATransaction.commit()
    }

    private func applyStyle() {
        let content = contentView.layer
        content?.cornerRadius = isFlat ? 0 : Self.radius
        // No outline: a soft shadow alone lifts the card, so edges never stack up as lines.
        content?.borderWidth = 0
        content?.backgroundColor = fillColor.cgColor
        highlight.isHidden = isFlat
        layer?.shadowColor = Theme.blue.cgColor
        layer?.shadowOpacity = isFlat ? 0 : 0.12
        layer?.shadowRadius = 14
        layer?.shadowOffset = CGSize(width: 0, height: -3)
        needsLayout = true
    }
}

/// A split view whose divider melts into the window's blue-white background.
final class ThemedSplitView: NSSplitView {
    override var dividerColor: NSColor { Theme.chrome }
    /// No line: the gap between the cards is the divider (it still drags to resize).
    override func drawDivider(in rect: NSRect) {
        Theme.chrome.setFill()
        rect.fill()
    }
}
