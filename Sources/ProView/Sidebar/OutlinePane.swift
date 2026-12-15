import PDFKit
import ReaderCore

/// The document's table of contents.
final class OutlinePane: NSObject, SidebarContent, NSOutlineViewDataSource, NSOutlineViewDelegate {
    /// Wraps PDFOutline so the outline view gets stable object identities.
    private final class Node {
        let outline: PDFOutline
        lazy var children: [Node] = outline.visibleChildren.map { Node($0) }
        init(_ outline: PDFOutline) { self.outline = outline }
    }

    private weak var session: ReaderSession?
    private let outlineView = NSOutlineView()
    private let scrollView = FadingScrollView()
    private let track = ScrollTrackView()
    /// The row of the section being read, shown by the track and an accent-coloured title.
    private var activeRow = -1
    private let emptyLabel = WrappingSecondaryLabel("No table of contents")
    private var roots: [Node] = []
    /// Every entry with a destination, in reading order (parents before their children).
    private var starts: [(node: Node, page: PDFPage, top: Double)] = []
    let view = NSView()

    init(session: ReaderSession) {
        self.session = session
        super.init()
        let column = NSTableColumn(identifier: .init("title"))
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .sourceList
        // The track and the coloured title mark the current section instead of a selection fill.
        outlineView.selectionHighlightStyle = .none
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.target = self
        outlineView.action = #selector(rowClicked(_:))
        NotificationCenter.default.addObserver(self, selector: #selector(readingPositionChanged(_:)),
                                               name: ReaderSession.readingPositionDidChange, object: session)
        scrollView.documentView = outlineView
        scrollView.pin(to: view)
        track.frame = outlineView.bounds
        track.autoresizingMask = [.width, .height]
        outlineView.addSubview(track)
        NotificationCenter.default.addObserver(self, selector: #selector(rowsChanged(_:)),
                                               name: NSOutlineView.itemDidExpandNotification, object: outlineView)
        NotificationCenter.default.addObserver(self, selector: #selector(rowsChanged(_:)),
                                               name: NSOutlineView.itemDidCollapseNotification, object: outlineView)
        // Top and sides only: pinning the bottom too would stretch the label to the
        // sidebar's height, and its resistance to stretching outranks the window's
        // size, so the whole window would shrink to fit the label.
        view.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            emptyLabel.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8)
        ])
    }

    func reload() {
        roots = session?.pdfView.document?.outlineRoot.map { Node($0).children } ?? []
        emptyLabel.isHidden = !roots.isEmpty
        outlineView.reloadData()
        roots.filter { $0.outline.isOpen }.forEach { outlineView.expandItem($0) }
        starts = []
        collectStarts(roots)
        activeRow = -1
        updateTrack()
        highlightCurrentSection()
    }

    @objc private func rowsChanged(_ notification: Notification) {
        // Expanding or collapsing moves rows; the current section's row index changes with them.
        DispatchQueue.main.async { [weak self] in
            self?.updateTrack()
            self?.activeRow = -2
            self?.highlightCurrentSection()
        }
    }

    /// The track follows each title's indent, just left of its text.
    private func updateTrack() {
        outlineView.layoutSubtreeIfNeeded()
        track.frame = outlineView.bounds
        let stops = (0..<outlineView.numberOfRows).map { row -> ScrollTrackView.Stop in
            let rect = outlineView.rect(ofRow: row)
            let cell = outlineView.frameOfCell(atColumn: 0, row: row)
            return ScrollTrackView.Stop(top: rect.minY, bottom: rect.maxY, x: cell.minX + 4)
        }
        track.setStops(stops)
    }

    private func styleRows() {
        for row in 0..<outlineView.numberOfRows {
            guard let cell = outlineView.view(atColumn: 0, row: row, makeIfNecessary: false) as? NSTableCellView else { continue }
            style(cell, active: row == activeRow)
        }
    }

    private func style(_ cell: NSTableCellView, active: Bool) {
        cell.textField?.textColor = active ? .controlAccentColor : .labelColor
        cell.textField?.font = .systemFont(ofSize: NSFont.systemFontSize, weight: active ? .semibold : .regular)
    }

    func didShow() {
        highlightCurrentSection()
    }

    private func collectStarts(_ nodes: [Node]) {
        for node in nodes {
            if let start = node.outline.start { starts.append((node, start.page, start.top)) }
            collectStarts(node.children)
        }
    }

    // MARK: Following the reader

    @objc private func readingPositionChanged(_ notification: Notification) {
        guard view.window != nil else { return }
        highlightCurrentSection()
    }

    /// Selects the entry for the section being read: the deepest one that starts at or before
    /// the reading position. If it sits inside a collapsed entry, that entry is selected instead,
    /// so the list never expands on its own.
    private func highlightCurrentSection() {
        guard let session, let document = session.pdfView.document, !starts.isEmpty,
              let position = session.readingPosition() else { return }
        var nodes: [Node] = []
        let marks = starts.compactMap { start -> SectionMark? in
            let page = document.index(for: start.page)
            guard page != NSNotFound else { return nil }
            nodes.append(start.node)
            return SectionMark(title: String(nodes.count - 1), page: page, top: start.top)
        }
        let row: Int
        if let found = SectionLookup.section(atPage: position.page, top: position.top, in: marks),
           let index = Int(found.title) {
            var item: Any? = nodes[index]
            while let current = item, outlineView.row(forItem: current) < 0 {
                item = outlineView.parent(forItem: current)
            }
            row = item.map { outlineView.row(forItem: $0) } ?? -1
        } else {
            row = -1
        }
        guard row != activeRow else { return }
        let animated = activeRow >= 0
        activeRow = row
        if row < 0 {
            outlineView.deselectAll(nil)
            track.setActive(nil, animated: animated)
        } else {
            outlineView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            track.setActive(row...row, animated: animated)
            scrollToKeepVisible(row)
        }
        styleRows()
    }

    /// Brings the current section into view smoothly, with a little room around it.
    private func scrollToKeepVisible(_ row: Int) {
        let rect = outlineView.rect(ofRow: row).insetBy(dx: 0, dy: -36)
        let visible = scrollView.contentView.bounds
        guard rect.minY < visible.minY || rect.maxY > visible.maxY else { return }
        let maxY = max(0, outlineView.frame.height - visible.height)
        let y = min(max(0, rect.minY < visible.minY ? rect.minY : rect.maxY - visible.height), maxY)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.25
            context.allowsImplicitAnimation = true
            scrollView.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: y))
        }
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? Node)?.children.count ?? roots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? Node)?.children[index] ?? roots[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        ((item as? Node)?.children.isEmpty ?? true) == false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        let label = NSTextField(labelWithString: (item as? Node)?.outline.displayLabel ?? "")
        label.lineBreakMode = .byTruncatingTail
        let cell = NSTableCellView()
        cell.textField = label
        // Room on the left for the track.
        label.pin(to: cell, insets: NSEdgeInsets(top: 2, left: 14, bottom: 2, right: 2))
        style(cell, active: outlineView.row(forItem: item) == activeRow)
        return cell
    }

    @objc private func rowClicked(_ sender: Any?) {
        guard let node = outlineView.item(atRow: outlineView.clickedRow) as? Node, let session else { return }
        if let destination = node.outline.destination {
            session.pdfView.go(to: destination)
        } else if let action = node.outline.action as? PDFActionGoTo {
            session.pdfView.go(to: action.destination)
        } else if let action = node.outline.action as? PDFActionURL, let url = action.url {
            LinkGuard.open(url, from: view.window)
        }
    }
}
