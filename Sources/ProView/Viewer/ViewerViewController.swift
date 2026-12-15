import AppKit
import PDFKit
import ReaderCore

/// Shows the document, or the unlock screen while it is password protected.
final class ViewerViewController: NSViewController {
    private let session: ReaderSession
    private let lockedView = LockedDocumentView()
    private let pageIndicator = PageIndicatorView()
    /// The current section's name, beside the scroller's thumb.
    private let sectionIndicator = PageIndicatorView(font: .systemFont(ofSize: 13, weight: .medium),
                                                     truncation: .byTruncatingTail)
    private var sectionIndicatorY: NSLayoutConstraint?
    /// Colour swatches, shown while a markup tool is active.
    private let colorBar = ColorPaletteBar()
    /// Set once a colour is picked; the bar stays away until a tool or markup is chosen again.
    private var colorBarDismissed = false
    /// The page area, as a rounded card on the window's blue-white background.
    private let card = ThemedCardView()
    private var cardInsets: [NSLayoutConstraint] = []

    init(session: ReaderSession) {
        self.session = session
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        view.wantsLayer = true
        view.layer?.backgroundColor = Theme.chrome.cgColor
        card.fillColor = Theme.canvas
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        cardInsets = [
            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 2),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            card.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8)
        ]
        NSLayoutConstraint.activate(cardInsets)
        session.pdfView.pin(to: card.contentView)
        lockedView.pin(to: card.contentView)
        removeToolbarInset()

        pageIndicator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pageIndicator)
        NSLayoutConstraint.activate([
            pageIndicator.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            pageIndicator.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -18),
            pageIndicator.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40),
            pageIndicator.heightAnchor.constraint(equalToConstant: 26)
        ])

        sectionIndicator.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(sectionIndicator)
        let y = sectionIndicator.centerYAnchor.constraint(equalTo: card.topAnchor, constant: 40)
        sectionIndicatorY = y
        NSLayoutConstraint.activate([
            y,
            // Clear of the overlay scroller, as if pointing at its thumb.
            sectionIndicator.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            sectionIndicator.widthAnchor.constraint(lessThanOrEqualToConstant: 260),
            sectionIndicator.widthAnchor.constraint(lessThanOrEqualTo: card.widthAnchor, multiplier: 0.5),
            sectionIndicator.heightAnchor.constraint(equalToConstant: 28)
        ])

        colorBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(colorBar)
        NSLayoutConstraint.activate([
            colorBar.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            colorBar.topAnchor.constraint(equalTo: card.topAnchor, constant: 12)
        ])
    }

    /// Slideshows show the page edge to edge, without the card.
    var showsCard: Bool = true {
        didSet {
            guard showsCard != oldValue else { return }
            card.isFlat = !showsCard
            NSLayoutConstraint.deactivate(showsCard ? flatInsets : cardInsets)
            NSLayoutConstraint.activate(showsCard ? cardInsets : flatInsets)
            updateColorBar()
        }
    }

    private lazy var flatInsets: [NSLayoutConstraint] = [
        card.topAnchor.constraint(equalTo: view.topAnchor),
        card.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        card.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        card.bottomAnchor.constraint(equalTo: view.bottomAnchor)
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        lockedView.onUnlock = { [weak self] password in self?.session.unlock(with: password) ?? false }
        colorBar.onPick = { [weak self] color in
            self?.session.color = color
            self?.colorBarDismissed = true
            self?.updateColorBar()
        }
        session.observe { [weak self] event in
            switch event {
            case .documentLoaded:
                self?.loadSections()
                self?.refresh()
                self?.observeScrolling()
            case .toolChanged, .annotationSelectionChanged:
                self?.colorBarDismissed = false
                self?.updateColorBar()
            case .colorChanged:
                self?.updateColorBar()
            default:
                break
            }
        }
        loadSections()
        refresh()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        observeScrolling()
    }

    /// The page card already starts below the toolbar, so the PDF view mustn't also pad for it
    /// (that pad hid the top of the first page under the card's edge).
    private func removeToolbarInset() {
        func scrollViews(in view: NSView) -> [NSScrollView] {
            view.subviews.flatMap { ($0 as? NSScrollView).map { [$0] } ?? scrollViews(in: $0) }
        }
        let found = scrollViews(in: session.pdfView) + [session.pdfView.documentView?.enclosingScrollView].compactMap { $0 }
        for scroll in found where scroll.automaticallyAdjustsContentInsets || scroll.contentInsets.top != 0 {
            scroll.automaticallyAdjustsContentInsets = false
            scroll.contentInsets = NSEdgeInsetsZero
        }
    }

    private func refresh() {
        removeToolbarInset()
        let locked = session.document != nil && session.isLocked
        lockedView.isHidden = !locked
        session.pdfView.isHidden = locked
        pageIndicator.hideNow()
        sectionIndicator.hideNow()
        if locked {
            lockedView.reset()
            view.window?.makeFirstResponder(lockedView.passwordField)
        } else {
            view.window?.makeFirstResponder(session.pdfView)
        }
        updateColorBar()
    }

    // MARK: Colour bar

    /// Shown while a markup tool is chosen (or a markup is selected, to recolour it),
    /// for editable documents outside slideshows. Picking a colour hides it until a tool
    /// (even the same one) or a markup is chosen again.
    private func updateColorBar() {
        colorBar.select(session.color)
        let editing = session.tool != .select || session.pdfView.interaction.selected != nil
        colorBar.setShown(editing && !colorBarDismissed && showsCard && session.canModify && !session.pdfView.isHidden)
    }

    // MARK: Page indicator

    private var observedClipView: NSClipView?

    /// PDFView scrolls inside its own scroll view; watch its clip view.
    private func observeScrolling() {
        guard let clip = session.pdfView.documentView?.enclosingScrollView?.contentView,
              clip !== observedClipView else { return }
        if let old = observedClipView {
            NotificationCenter.default.removeObserver(self, name: NSView.boundsDidChangeNotification, object: old)
        }
        observedClipView = clip
        clip.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(didScroll(_:)),
                                               name: NSView.boundsDidChangeNotification, object: clip)
    }

    @objc private func didScroll(_ notification: Notification) {
        session.noteScrolled()
        let inSlideshow = (view.window?.windowController as? DocumentWindowController)?.slideshow != nil
        guard !session.isRestoringState, !session.pdfView.isHidden, !inSlideshow else { return }
        flashPage()
        flashSection()
    }

    private func flashPage() {
        let count = session.pageCount
        guard AppPreferences.showsPageIndicator, count > 1 else { return }
        let index = session.currentPageIndex
        let label = session.label(forPage: index)
        let number = "\(index + 1)"
        let text = label == number ? "Page \(number) of \(count)" : "Page \(label) (\(number) of \(count))"
        pageIndicator.flash(text)
    }

    // MARK: Section indicator

    /// Where a top-level entry of the table of contents starts. Pages are kept
    /// rather than indexes, so the marks stay right when pages are moved or deleted.
    private struct SectionStart {
        let title: String
        let page: PDFPage
        let top: Double
    }

    private var sections: [SectionStart] = []

    /// The main sections: the outline's top level, or the level below when the
    /// top level is a single entry (often the document's own title).
    private func loadSections() {
        var level = session.pdfView.document?.outlineRoot?.visibleChildren ?? []
        while level.count == 1, let only = level.first, !only.visibleChildren.isEmpty {
            level = only.visibleChildren
        }
        sections = level.compactMap { item in
            guard let title = item.displayLabel, let start = item.start else { return nil }
            return SectionStart(title: title, page: start.page, top: start.top)
        }
        sectionIndicator.hideNow()
    }

    private func flashSection() {
        guard AppPreferences.showsSectionIndicator, !sections.isEmpty,
              let document = session.pdfView.document,
              let thumb = thumbCentre(), let title = currentSectionTitle(in: document) else {
            sectionIndicator.hideNow()
            return
        }
        // Keep the whole pill inside the card.
        let half: CGFloat = 14 + 4
        sectionIndicatorY?.constant = min(max(thumb, half), max(half, card.bounds.height - half))
        sectionIndicator.flash(title)
    }

    private func currentSectionTitle(in document: PDFDocument) -> String? {
        guard let position = session.readingPosition() else { return nil }
        let marks = sections.compactMap { start -> SectionMark? in
            let page = document.index(for: start.page)
            return page == NSNotFound ? nil : SectionMark(title: start.title, page: page, top: start.top)
        }
        return SectionLookup.section(atPage: position.page, top: position.top, in: marks)?.title
    }

    /// The vertical centre of the scroller's thumb, measured down from the top of
    /// the card, worked out from the scroll position since overlay scrollers hide.
    /// Nil when the document doesn't scroll vertically.
    private func thumbCentre() -> CGFloat? {
        guard let scroll = session.pdfView.documentView?.enclosingScrollView,
              let document = scroll.documentView else { return nil }
        let clip = scroll.contentView
        let visible = clip.bounds
        let content = document.frame
        let range = content.height - visible.height
        guard range > 1 else { return nil }
        let fromTop = clip.isFlipped ? visible.minY - content.minY : content.maxY - visible.maxY
        let fraction = min(max(fromTop / range, 0), 1)

        let frame = scroll.convert(scroll.bounds, to: card)
        let trackTop = (card.isFlipped ? frame.minY : card.bounds.height - frame.maxY) + 2
        let track = frame.height - 4
        let thumb = min(track, max(track * visible.height / content.height, 24))
        return trackTop + fraction * (track - thumb) + thumb / 2
    }
}
