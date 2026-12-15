import AppKit

/// A small translucent capsule that shows where the person is while they scroll
/// and fades away once they stop, like Preview and Books. Used for the page
/// number (bottom centre) and the section name (beside the scroller).
final class PageIndicatorView: NSView {
    private let material = NSVisualEffectView()
    private let label = NSTextField(labelWithString: "")
    private var hideWork: DispatchWorkItem?

    /// How long the capsule stays after the last scroll.
    private static let lingering: TimeInterval = 1.2

    init(font: NSFont = .monospacedDigitSystemFont(ofSize: 12, weight: .medium),
         truncation: NSLineBreakMode = .byTruncatingMiddle) {
        super.init(frame: .zero)
        wantsLayer = true
        alphaValue = 0
        isHidden = true
        setAccessibilityElement(false)

        material.material = .popover
        material.blendingMode = .withinWindow
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerCurve = .continuous
        material.layer?.masksToBounds = true
        material.layer?.borderWidth = 0.5
        material.pin(to: self)

        label.font = font
        label.textColor = .labelColor
        label.alignment = .center
        label.lineBreakMode = truncation
        label.pin(to: material, insets: NSEdgeInsets(top: 5, left: 14, bottom: 5, right: 14))
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        material.layer?.cornerRadius = bounds.height / 2
        updateBorder()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateBorder()
    }

    /// Dynamic colours resolve per appearance; convert under the current one.
    private func updateBorder() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            material.layer?.borderColor = NSColor.separatorColor.cgColor
        }
    }

    /// Shows `text`, then hides after a short pause.
    func flash(_ text: String) {
        label.stringValue = text
        hideWork?.cancel()
        if isHidden || alphaValue < 1 { fade(to: 1) }
        let work = DispatchWorkItem { [weak self] in self?.fade(to: 0) }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lingering, execute: work)
    }

    func hideNow() {
        hideWork?.cancel()
        alphaValue = 0
        isHidden = true
    }

    private func fade(to alpha: CGFloat) {
        if alpha > 0 { isHidden = false }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduceMotion ? 0 : (alpha > 0 ? 0.15 : 0.3)
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.6, 1)
            animator().alphaValue = alpha
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                if alpha == 0, self?.alphaValue == 0 { self?.isHidden = true }
            }
        })
    }
}
