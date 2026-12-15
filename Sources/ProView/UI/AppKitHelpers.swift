import AppKit

extension NSView {
    /// Pins the view to every edge of `container`, adding it as a subview.
    func pin(to container: NSView, insets: NSEdgeInsets = NSEdgeInsetsZero) {
        translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(self)
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: insets.left),
            trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -insets.right),
            topAnchor.constraint(equalTo: container.topAnchor, constant: insets.top),
            bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -insets.bottom)
        ])
    }
}

extension NSImage {
    /// An SF Symbol, falling back to an empty image rather than crashing.
    static func symbol(_ name: String, _ description: String) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: description) ?? NSImage()
    }

    /// A toolbar glyph: every toolbar symbol shares one size and weight, in the brand blue,
    /// so the icons read as a set.
    static func toolbarSymbol(_ name: String, _ description: String) -> NSImage {
        let base = symbol(name, description)
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular, scale: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [Theme.blue]))
        return base.withSymbolConfiguration(config) ?? base
    }
}

extension NSTextField {
    /// A non-editable, secondary label used for status and empty-state text.
    static func secondaryLabel(_ text: String = "") -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.textColor = .secondaryLabelColor
        label.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        label.lineBreakMode = .byTruncatingTail
        label.alignment = .center
        return label
    }
}

extension NSSavePanel {
    /// Presents the panel as a sheet and returns the chosen location.
    func chooseURL(in window: NSWindow?) async -> URL? {
        let response: NSApplication.ModalResponse
        if let window {
            response = await beginSheetModal(for: window)
        } else {
            response = runModal()
        }
        return response == .OK ? url : nil
    }
}

/// Secondary text for narrow, resizable places such as the sidebar. It wraps to
/// whatever width it is given and never asks for more, so the sidebar keeps the
/// width the person chose instead of growing to fit a long message.
final class WrappingSecondaryLabel: NSTextField {
    init(_ text: String = "") {
        super.init(frame: .zero)
        stringValue = text
        isEditable = false
        isSelectable = false
        isBezeled = false
        drawsBackground = false
        textColor = .secondaryLabelColor
        font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        alignment = .center
        lineBreakMode = .byWordWrapping
        maximumNumberOfLines = 0
        cell?.wraps = true
        cell?.truncatesLastVisibleLine = false
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { nil }

    /// Wrap at the current width, and report the height that needs.
    override func layout() {
        super.layout()
        if preferredMaxLayoutWidth != bounds.width {
            preferredMaxLayoutWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }
}

/// A text field cell that centres its text vertically, so a bezeled field in the
/// toolbar doesn't leave the text sitting low in the box.
final class VerticallyCenteredTextFieldCell: NSTextFieldCell {
    private func centered(_ rect: NSRect) -> NSRect {
        var r = super.drawingRect(forBounds: rect)
        let height = cellSize(forBounds: rect).height
        if height < r.height { r.origin.y += (r.height - height) / 2; r.size.height = height }
        return r
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect { centered(rect) }

    override func select(withFrame rect: NSRect, in view: NSView, editor: NSText, delegate: Any?,
                         start: Int, length: Int) {
        super.select(withFrame: centered(rect), in: view, editor: editor, delegate: delegate,
                     start: start, length: length)
    }

    override func edit(withFrame rect: NSRect, in view: NSView, editor: NSText, delegate: Any?, event: NSEvent?) {
        super.edit(withFrame: centered(rect), in: view, editor: editor, delegate: delegate, event: event)
    }
}

/// The toolbar's page-number field.
final class PageNumberField: NSTextField {
    override class var cellClass: AnyClass? {
        get { VerticallyCenteredTextFieldCell.self }
        set {}
    }
}
