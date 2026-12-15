import AppKit
import QuartzCore

/// A thin track beside a sidebar list that follows each row's indent, bending smoothly
/// (an S-curve) where the depth changes, with a highlighted stretch marking the rows that
/// match what is on screen in the document. It lives inside the list's document view,
/// so it scrolls with the rows; only a mask moves when the highlight changes, so nothing
/// re-lays out while it animates.
final class ScrollTrackView: NSView {
    /// One row's vertical extent and the track's x position beside it (list coordinates).
    struct Stop: Equatable {
        let top: CGFloat
        let bottom: CGFloat
        let x: CGFloat
    }

    /// Space between a row's edge and where its straight part of the track starts.
    private static let inset: CGFloat = 6

    private let base = CAShapeLayer()
    private let highlight = CAShapeLayer()
    private let reveal = CALayer()
    private let dot = CALayer()
    private var stops: [Stop] = []
    private var active: ClosedRange<Int>?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
        base.fillColor = nil
        base.lineWidth = 1.5
        base.lineCap = .round
        highlight.fillColor = nil
        highlight.lineWidth = 2.5
        highlight.lineCap = .round
        reveal.backgroundColor = NSColor.black.cgColor
        highlight.mask = reveal
        dot.bounds = CGRect(x: 0, y: 0, width: 7, height: 7)
        dot.cornerRadius = 3.5
        [base, highlight, dot].forEach { layer?.addSublayer($0) }
        applyColors()
        setActive(nil, animated: false)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            base.strokeColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor
            highlight.strokeColor = NSColor.controlAccentColor.cgColor
            dot.backgroundColor = NSColor.controlAccentColor.cgColor
        }
    }

    /// Redraws the track for new rows; keeps the highlight on the same row indexes.
    func setStops(_ newStops: [Stop]) {
        guard newStops != stops else { return }
        stops = newStops
        let path = CGMutablePath()
        let inset = Self.inset
        for (index, stop) in stops.enumerated() {
            let start = CGPoint(x: stop.x, y: stop.top + min(inset, (stop.bottom - stop.top) / 2))
            if index == 0 {
                path.move(to: start)
            } else {
                // From the end of the row above to the start of this one: vertical at both
                // ends, so a change of indent reads as one smooth bend.
                let previous = stops[index - 1]
                let from = CGPoint(x: previous.x, y: previous.bottom - min(inset, (previous.bottom - previous.top) / 2))
                let reach = (start.y - from.y) * 0.66
                path.addCurve(to: start, control1: CGPoint(x: from.x, y: from.y + reach),
                              control2: CGPoint(x: start.x, y: start.y - reach))
            }
            path.addLine(to: CGPoint(x: stop.x, y: stop.bottom - min(inset, (stop.bottom - stop.top) / 2)))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = bounds
        highlight.frame = bounds
        base.path = path
        highlight.path = path
        CATransaction.commit()
        if let active, !stops.indices.contains(active.upperBound) { self.active = nil }
        setActive(self.active, animated: false)
    }

    /// Highlights rows `range` (nil hides the highlight), sliding there when `animated`.
    func setActive(_ range: ClosedRange<Int>?, animated: Bool) {
        let range = range.flatMap { stops.indices.contains($0.lowerBound) && stops.indices.contains($0.upperBound) ? $0 : nil }
        active = range
        CATransaction.begin()
        let animates = animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        CATransaction.setDisableActions(!animates)
        CATransaction.setAnimationDuration(0.22)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        if let range {
            let first = stops[range.lowerBound], last = stops[range.upperBound]
            let inset = Self.inset
            let top = first.top + min(inset, (first.bottom - first.top) / 2)
            let bottom = last.bottom - min(inset, (last.bottom - last.top) / 2)
            reveal.frame = CGRect(x: -20, y: top - 1, width: bounds.width + 40, height: max(2, bottom - top + 2))
            dot.position = CGPoint(x: first.x, y: top)
            dot.opacity = 1
            highlight.opacity = 1
        } else {
            reveal.frame = CGRect(x: -20, y: reveal.frame.midY, width: bounds.width + 40, height: 0)
            dot.opacity = 0
            highlight.opacity = 0
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = bounds
        highlight.frame = bounds
        CATransaction.commit()
    }
}

/// A sidebar scroll view without a solid scroller: it scrolls with the trackpad or wheel,
/// and its top and bottom edges fade out while there is more to scroll that way.
final class FadingScrollView: NSScrollView {
    private static let fade: CGFloat = 22
    private let fadeMask = CAGradientLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        hasVerticalScroller = false
        hasHorizontalScroller = false
        drawsBackground = false
        wantsLayer = true
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(boundsChanged(_:)),
                                               name: NSView.boundsDidChangeNotification, object: contentView)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func boundsChanged(_ notification: Notification) { updateFade() }

    override func tile() {
        super.tile()
        updateFade()
    }

    override func reflectScrolledClipView(_ clipView: NSClipView) {
        super.reflectScrolledClipView(clipView)
        updateFade()
    }

    private func updateFade() {
        guard let layer, bounds.height > 0 else { return }
        let visible = contentView.bounds
        let content = documentView?.frame.height ?? 0
        let flippedDocument = documentView?.isFlipped ?? true
        let offset = flippedDocument ? visible.minY : content - visible.maxY
        let moreAbove = offset > 1
        let moreBelow = content - offset - visible.height > 1
        guard moreAbove || moreBelow else {
            if layer.mask != nil { layer.mask = nil }
            return
        }
        let edge = min(0.45, Self.fade / bounds.height)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fadeMask.frame = layer.bounds
        let clear = NSColor.clear.cgColor, solid = NSColor.black.cgColor
        fadeMask.colors = [moreAbove ? clear : solid, solid, solid, moreBelow ? clear : solid]
        fadeMask.locations = [0, NSNumber(value: Double(edge)), NSNumber(value: Double(1 - edge)), 1]
        // Top to bottom, whichever way this layer's y axis runs.
        let topDown = layer.contentsAreFlipped()
        fadeMask.startPoint = CGPoint(x: 0.5, y: topDown ? 0 : 1)
        fadeMask.endPoint = CGPoint(x: 0.5, y: topDown ? 1 : 0)
        if layer.mask !== fadeMask { layer.mask = fadeMask }
        CATransaction.commit()
    }
}
