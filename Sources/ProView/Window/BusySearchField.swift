import AppKit

/// A search field that shows a small spinner at its right edge, beside the clear
/// button, while a search or question takes a moment. Quick searches never show it:
/// it appears only after a short delay, so it can't flash.
final class BusySearchField: NSSearchField {
    private let spinner = NSProgressIndicator()
    private var pendingShow: DispatchWorkItem?
    private static let showDelay: TimeInterval = 0.15
    private static let spinnerSize: CGFloat = 14

    override class var cellClass: AnyClass? {
        get { BusySearchFieldCell.self }
        set {}
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isIndeterminate = true
        spinner.isDisplayedWhenStopped = false
        spinner.setAccessibilityLabel("Searching")
        addSubview(spinner)
    }

    required init?(coder: NSCoder) { nil }

    private var busyCell: BusySearchFieldCell? { cell as? BusySearchFieldCell }

    /// Shows the spinner (after a short delay) or hides it at once.
    func setBusy(_ busy: Bool) {
        pendingShow?.cancel()
        pendingShow = nil
        if busy {
            guard busyCell?.reservesSpinnerSpace != true else { return }
            let work = DispatchWorkItem { [weak self] in self?.showSpinner(true) }
            pendingShow = work
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.showDelay, execute: work)
        } else {
            showSpinner(false)
        }
    }

    private func showSpinner(_ show: Bool) {
        guard busyCell?.reservesSpinnerSpace != show else { return }
        busyCell?.reservesSpinnerSpace = show
        if show { spinner.startAnimation(nil) } else { spinner.stopAnimation(nil) }
        needsLayout = true
        // While typing, the text lives in the field editor's clip view; resize it too.
        if let editor = currentEditor() as? NSTextView, let cell = busyCell {
            editor.superview?.frame = cell.searchTextRect(forBounds: bounds)
        }
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        guard let cell = busyCell else { return }
        let clear = cell.cancelButtonRect(forBounds: bounds)
        let size = Self.spinnerSize
        spinner.frame = NSRect(x: clear.minX - size - 2, y: (bounds.height - size) / 2, width: size, height: size)
    }
}

/// Keeps the typed text clear of the spinner while it is showing.
final class BusySearchFieldCell: NSSearchFieldCell {
    var reservesSpinnerSpace = false

    private static let spinnerRoom: CGFloat = 18

    override func searchTextRect(forBounds rect: NSRect) -> NSRect {
        var area = super.searchTextRect(forBounds: rect)
        if reservesSpinnerSpace { area.size.width = max(0, area.width - Self.spinnerRoom) }
        return area
    }

    /// Text drawn while not editing uses this rectangle; shorten it the same way.
    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        var area = super.drawingRect(forBounds: rect)
        if reservesSpinnerSpace { area.size.width = max(0, area.width - Self.spinnerRoom) }
        return area
    }
}
