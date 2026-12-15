import AppKit
import PDFKit
import ReaderCore

/// Events that views observe to refresh themselves.
enum SessionEvent {
    case documentLoaded, pagesChanged, annotationsChanged, bookmarksChanged
    case searchUpdated, toolChanged, colorChanged, annotationSelectionChanged
}

/// Per-window state shared by the viewer, sidebar, toolbar and menu commands.
final class ReaderSession: NSObject {
    let pdfView = ReaderPDFView()
    let search = DocumentSearch()
    private(set) weak var document: ReaderDocument?
    private(set) var annotationEditor: AnnotationEditor?
    private(set) var pageEditor: PageEditor?
    var bookmarks = BookmarkSet()
    /// Passages for question search, built on first use and dropped when pages change.
    var passageCache: [Passage]?
    var questionTask: Task<Void, Never>?
    /// The send-on-open request for the current content, if one is running.
    var prewarmTask: Task<Void, Never>?
    /// Suppresses saving the reading position while a document is being (re)displayed.
    var isRestoringState = false
    private var observers: [(SessionEvent) -> Void] = []

    var appearance: ReadingAppearance = AppPreferences.appearance.resolved {
        didSet { appearance.apply(to: pdfView) }
    }
    /// True until the person picks an appearance for this window from the View menu;
    /// until then the window follows the Settings choice (and Light/Dark Mode).
    private(set) var followsAppearancePreference = true
    private var hasAppliedInitialZoom = false
    private var systemAppearanceObservation: NSKeyValueObservation?
    private var shownMatchesVersion = 0

    var pdf: PDFDocument? { document?.pdf }
    var isLocked: Bool { pdf?.isLocked ?? true }
    var canModify: Bool { pdf.map { document?.access.canModify($0) ?? false } ?? false }
    var canCopy: Bool { pdf.map { document?.access.canCopy($0) ?? false } ?? false }
    var canSpeak: Bool { pdf.map { document?.access.canSpeak($0) ?? false } ?? false }
    var canRequestOwnerAccess: Bool { pdf.map { document?.access.canRequestOwnerAccess($0) ?? false } ?? false }

    var tool: AnnotationTool {
        get { pdfView.interaction.tool }
        set { pdfView.interaction.tool = newValue; notify(.toolChanged) }
    }

    var color: AnnotationColor {
        get { pdfView.interaction.color }
        set {
            pdfView.interaction.color = newValue
            pdfView.interaction.recolorSelection()
            notify(.colorChanged)
        }
    }

    override init() {
        super.init()
        pdfView.delegate = self
        pdfView.canCopy = { [weak self] in self?.canCopy ?? false }
        pdfView.interaction.canEdit = { [weak self] in self?.canModify ?? false }
        pdfView.interaction.onSelectionChange = { [weak self] in self?.notify(.annotationSelectionChanged) }
        // Undo and redo move annotations without going through the view; keep its outline in step.
        observe { [weak self] event in
            if case .annotationsChanged = event {
                self?.pdfView.interaction.dropRemovedSelection()
                self?.pdfView.refreshSelectionOutline()
            }
        }
        search.onUpdate = { [weak self] in self?.searchDidUpdate() }
        appearance.apply(to: pdfView)
        pdfView.displayMode = AppPreferences.layout.mode
        pdfView.displaysPageBreaks = AppPreferences.showsPageGaps
        observePreferences()
        NotificationCenter.default.addObserver(self, selector: #selector(pageDidChange(_:)),
                                               name: .PDFViewPageChanged, object: pdfView)
        NotificationCenter.default.addObserver(self, selector: #selector(annotationWillHit(_:)),
                                               name: .PDFViewAnnotationWillHit, object: pdfView)
    }

    func observe(_ handler: @escaping (SessionEvent) -> Void) {
        observers.append(handler)
    }

    func notify(_ event: SessionEvent) {
        observers.forEach { $0(event) }
    }

    // MARK: Loading

    func attach(_ document: ReaderDocument) {
        self.document = document
        let recorder = UndoRecorder(undoManager: { [weak document] in document?.undoManager },
                                    didChange: { [weak self] in self?.contentDidChange() })
        annotationEditor = AnnotationEditor(recorder: recorder)
        pdfView.interaction.editor = annotationEditor
        let pages = PageEditor(recorder: recorder, document: { [weak document] in document?.pdf })
        pages.onChange = { [weak self] change in self?.pagesDidChange(change) }
        pageEditor = pages
        document.onContentReplaced = { [weak self] in self?.reload() }
        reload()
    }

    /// Displays the document if it is readable; locked documents wait for `unlock`.
    func reload() {
        cancelQuestion()
        prewarmTask?.cancel()
        prewarmTask = nil
        passageCache = nil
        search.clear()
        pdfView.interaction.select(nil)
        isRestoringState = true
        if let pdf, !isLocked { AnnotationFactory.adoptAnswerLines(in: pdf) }
        pdfView.document = isLocked ? nil : pdf
        applyInitialZoom()
        restoreState()
        notify(.documentLoaded)
    }

    /// The Settings zoom, once per window, when there are pages to measure.
    private func applyInitialZoom() {
        guard !hasAppliedInitialZoom, pdfView.document != nil else { return }
        hasAppliedInitialZoom = true
        switch AppPreferences.zoom {
        case .fitPage:
            pdfView.autoScales = true
        case .actualSize:
            pdfView.autoScales = false
            pdfView.scaleFactor = 1
        case .fitWidth:
            // Needs the final view width, which is known after the window lays out.
            DispatchQueue.main.async { [weak self] in self?.pdfView.zoomToFitWidth() }
        }
    }

    /// An appearance chosen for this window only.
    func chooseAppearance(_ choice: ReadingAppearance) {
        followsAppearancePreference = false
        appearance = choice
    }

    // MARK: Settings

    private func observePreferences() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(preferencesDidChange(_:)), name: AppPreferences.didChange, object: nil)
        center.addObserver(self, selector: #selector(readingHistoryCleared(_:)),
                           name: AppPreferences.readingHistoryCleared, object: nil)
        systemAppearanceObservation = NSApp?.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.followAppearancePreference() }
        }
    }

    @objc private func preferencesDidChange(_ notification: Notification) {
        followAppearancePreference()
        if pdfView.displaysPageBreaks != AppPreferences.showsPageGaps {
            pdfView.displaysPageBreaks = AppPreferences.showsPageGaps
            pdfView.layoutDocumentView()
        }
    }

    private func followAppearancePreference() {
        guard followsAppearancePreference else { return }
        let wanted = AppPreferences.appearance.resolved
        if wanted != appearance { appearance = wanted }
    }

    @objc private func readingHistoryCleared(_ notification: Notification) {
        bookmarks = BookmarkSet()
        notify(.bookmarksChanged)
    }

    func unlock(with password: String) -> Bool {
        guard let document, document.unlock(with: password) else { return false }
        reload()
        return true
    }

    // MARK: Navigation

    var pageCount: Int { pdfView.document?.pageCount ?? 0 }

    /// Posted (object: the session) as soon as scrolling brings another page into view.
    static let visiblePageDidChange = Notification.Name("ProViewVisiblePageDidChange")
    private var lastVisiblePage = -1

    /// The page being read. PDFKit's own current page only moves once the next page fills
    /// most of the view, which feels slow while scrolling. This is the first page shown
    /// whole (so going to a page shows that page even when zoomed out), or else the page
    /// under the middle of the view.
    var currentPageIndex: Int {
        guard let doc = pdfView.document else { return 0 }
        let visible = pdfView.bounds
        let pages = pdfView.visiblePages.sorted { doc.index(for: $0) < doc.index(for: $1) }
        if let whole = pages.first(where: { page in
            let frame = pdfView.convert(page.bounds(for: pdfView.displayBox), from: page)
            return visible.insetBy(dx: -1, dy: -1).contains(frame)
        }) {
            return doc.index(for: whole)
        }
        let middle = NSPoint(x: visible.midX, y: visible.midY)
        guard let page = pdfView.page(for: middle, nearest: true) ?? pdfView.currentPage else { return 0 }
        let index = doc.index(for: page)
        return index == NSNotFound ? 0 : index
    }

    /// Posted (object: the session) on every scroll, for views that follow the reading position.
    static let readingPositionDidChange = Notification.Name("ProViewReadingPositionDidChange")

    /// Where the person is reading: a line a quarter of the way down the view, where the eye
    /// usually is, so a heading counts once it has scrolled into view. `top` is in points from
    /// the top of the page.
    func readingPosition() -> (page: Int, top: Double)? {
        guard let document = pdfView.document else { return nil }
        let bounds = pdfView.bounds
        let depth = bounds.height * 0.25
        let point = NSPoint(x: bounds.midX, y: pdfView.isFlipped ? bounds.minY + depth : bounds.maxY - depth)
        guard let page = pdfView.page(for: point, nearest: true) else { return nil }
        let index = document.index(for: page)
        guard index != NSNotFound else { return nil }
        return (index, page.bounds(for: .cropBox).maxY - pdfView.convert(point, to: page).y)
    }

    /// Called on every scroll; announces the page as soon as it changes.
    func noteScrolled() {
        NotificationCenter.default.post(name: Self.readingPositionDidChange, object: self)
        let index = currentPageIndex
        guard index != lastVisiblePage else { return }
        lastVisiblePage = index
        NotificationCenter.default.post(name: Self.visiblePageDidChange, object: self)
        saveState()
    }

    /// Changes the page layout, staying on the page being read (PDFKit otherwise
    /// tends to jump back to the first page).
    func setLayout(_ layout: DisplayLayout) {
        keepingPage { pdfView.displayMode = layout.mode }
    }

    func toggle(_ option: DisplayOption) {
        guard option.isAvailable(in: pdfView) else { return }
        keepingPage { option.toggle(in: pdfView) }
    }

    /// PDFKit finishes a new layout on a later pass of the run loop and may ignore a jump
    /// made before then, so the page is restored now and once more after that pass.
    private func keepingPage(_ change: () -> Void) {
        let page = currentPageIndex
        change()
        pdfView.layoutDocumentView()
        goToPage(page)
        DispatchQueue.main.async { [weak self] in
            self?.pdfView.layoutDocumentView()
            self?.goToPage(page)
            self?.noteScrolled()
        }
    }

    func goToPage(_ index: Int) {
        guard let page = pdfView.document?.page(at: index) else { return }
        pdfView.go(to: page)
    }

    func label(forPage index: Int) -> String {
        pdfView.document?.page(at: index)?.label ?? "\(index + 1)"
    }

    // MARK: Changes

    private func contentDidChange() {
        pdfView.visiblePages.forEach { pdfView.annotationsChanged(on: $0) }
        notify(.annotationsChanged)
    }

    private func pagesDidChange(_ change: PageChange) {
        switch change {
        case let .inserted(index, count): bookmarks.pagesInserted(at: index, count: count)
        case let .removed(index): bookmarks.pageRemoved(at: index)
        case let .moved(source, destination): bookmarks.pageMoved(from: source, to: destination)
        case .rotated: break
        }
        if case .rotated = change {} else {
            cancelQuestion()
            passageCache = nil
            search.clear()
        }
        pdfView.layoutDocumentView()
        saveState()
        notify(.pagesChanged)
    }

    /// Redraws page highlights only when the matches change; progress-only updates
    /// (such as "searching…") leave the page alone, so nothing flickers.
    private func searchDidUpdate() {
        if search.matchesVersion != shownMatchesVersion {
            shownMatchesVersion = search.matchesVersion
            pdfView.highlightedSelections = search.matches.isEmpty ? nil : search.matches.map(\.selection)
            // A cleared or replaced search shouldn't leave the old match selected.
            if search.currentIndex == nil, pdfView.currentSelection != nil { pdfView.clearSelection() }
        }
        notify(.searchUpdated)
    }

    @objc private func pageDidChange(_ notification: Notification) {
        noteScrolled()
    }

    /// Form fields edit the document directly, outside the undo system.
    @objc private func annotationWillHit(_ notification: Notification) {
        guard canModify,
              let annotation = notification.userInfo?["PDFAnnotationHit"] as? PDFAnnotation,
              annotation.type == "Widget" else { return }
        document?.updateChangeCount(.changeDone)
    }
}
