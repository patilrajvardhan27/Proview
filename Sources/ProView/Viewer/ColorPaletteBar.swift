import AppKit

/// A floating row of colour swatches shown over the page while a markup tool is
/// active, so the colour is always one click away, even when the toolbar's
/// Color item has moved into the overflow menu.
final class ColorPaletteBar: NSView {
    var onPick: ((AnnotationColor) -> Void)?

    private let material = NSVisualEffectView()
    private var buttons: [SwatchButton] = []

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        isHidden = true
        alphaValue = 0
        setAccessibilityRole(.group)
        setAccessibilityLabel("Markup Color")

        material.material = .popover
        material.blendingMode = .withinWindow
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerCurve = .continuous
        material.layer?.masksToBounds = true
        material.layer?.borderWidth = 0.5
        material.pin(to: self)

        buttons = AnnotationColor.allCases.map { color in
            let button = SwatchButton(color: color)
            button.target = self
            button.action = #selector(picked(_:))
            return button
        }
        let stack = NSStackView(views: buttons)
        stack.orientation = .horizontal
        stack.spacing = 6
        stack.pin(to: material, insets: NSEdgeInsets(top: 5, left: 8, bottom: 5, right: 8))
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        material.layer?.cornerRadius = bounds.height / 2
        updateBorder()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            material.layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    /// Marks `color` as the current one.
    func select(_ color: AnnotationColor) {
        buttons.forEach { $0.isCurrent = $0.color == color }
    }

    /// Fades in or out; does nothing if already there.
    func setShown(_ shown: Bool) {
        guard shown != (!isHidden && alphaValue > 0) else { return }
        if shown { isHidden = false }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduceMotion ? 0 : 0.15
            animator().alphaValue = shown ? 1 : 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                if !shown, self?.alphaValue == 0 { self?.isHidden = true }
            }
        })
    }

    @objc private func picked(_ sender: SwatchButton) {
        onPick?(sender.color)
    }
}

/// One round colour button; the current colour gets an accent ring.
private final class SwatchButton: NSButton {
    let color: AnnotationColor
    var isCurrent = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(isCurrent ? "Selected" : nil)
        }
    }

    private static let size: CGFloat = 22

    init(color: AnnotationColor) {
        self.color = color
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size, height: Self.size))
        isBordered = false
        title = ""
        toolTip = color.title
        setAccessibilityLabel(color.title)
        translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.size),
            heightAnchor.constraint(equalToConstant: Self.size)
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let ring = bounds.insetBy(dx: 1, dy: 1)
        if isCurrent {
            let path = NSBezierPath(ovalIn: ring)
            path.lineWidth = 2
            NSColor.controlAccentColor.setStroke()
            path.stroke()
        }
        let dot = NSBezierPath(ovalIn: bounds.insetBy(dx: 4.5, dy: 4.5))
        color.color.setFill()
        dot.fill()
        NSColor.labelColor.withAlphaComponent(0.25).setStroke()
        dot.lineWidth = 0.5
        dot.stroke()
    }
}
