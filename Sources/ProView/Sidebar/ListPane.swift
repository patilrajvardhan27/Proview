import AppKit

/// One entry in a list-style sidebar pane.
struct ListRow {
    let title: String
    let detail: String
}

/// Reusable two-line list used by the search, bookmark and annotation panes.
final class ListPane: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    let view = NSView()
    var onSelect: (Int) -> Void = { _ in }
    var onDelete: ((Int) -> Void)?

    private let table = DeletableTableView()
    private let scrollView = FadingScrollView()
    private var track: ScrollTrackView?
    private let statusLabel = WrappingSecondaryLabel()
    private let emptyMessage: String
    private var rows: [ListRow] = []
    private var isUpdating = false
    private static let cellID = NSUserInterfaceItemIdentifier("ListPaneCell")

    init(emptyMessage: String) {
        self.emptyMessage = emptyMessage
        super.init()
        let column = NSTableColumn(identifier: .init("row"))
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .sourceList
        table.rowHeight = 40
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(rowClicked(_:))
        table.onDelete = { [weak self] row in self?.onDelete?(row) }

        scrollView.documentView = table
        let stack = NSStackView(views: [statusLabel, scrollView])
        stack.orientation = .vertical
        stack.spacing = 4
        stack.pin(to: view)
        // The message spans the sidebar (with a margin) and wraps, rather than
        // setting the sidebar's width from its length.
        statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -16).isActive = true
        scrollView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    /// Adds the curved track beside the rows; `setActiveRows` highlights part of it.
    func showTrack() {
        guard track == nil else { return }
        let view = ScrollTrackView(frame: table.bounds)
        view.autoresizingMask = [.width, .height]
        table.addSubview(view)
        track = view
        table.reloadData()
    }

    /// Highlights rows on the track (for example, those on the pages in view).
    func setActiveRows(_ range: ClosedRange<Int>?) {
        track?.setActive(range, animated: true)
    }

    private func updateTrack() {
        guard let track else { return }
        table.layoutSubtreeIfNeeded()
        track.frame = table.bounds
        track.setStops((0..<rows.count).map { row in
            let rect = table.rect(ofRow: row)
            return ScrollTrackView.Stop(top: rect.minY, bottom: rect.maxY, x: table.frameOfCell(atColumn: 0, row: row).minX + 5)
        })
    }

    /// Replaces the content. `status` overrides the automatic empty-state message.
    func update(_ rows: [ListRow], status: String? = nil, selected: Int? = nil) {
        self.rows = rows
        statusLabel.stringValue = status ?? (rows.isEmpty ? emptyMessage : "")
        statusLabel.isHidden = statusLabel.stringValue.isEmpty
        isUpdating = true
        table.reloadData()
        updateTrack()
        if let selected, rows.indices.contains(selected) {
            table.selectRowIndexes([selected], byExtendingSelection: false)
            table.scrollRowToVisible(selected)
        }
        isUpdating = false
    }

    /// Changes only the status line, leaving the rows (and their scroll position) alone.
    func setStatus(_ status: String?) {
        let text = status ?? (rows.isEmpty ? emptyMessage : "")
        guard statusLabel.stringValue != text else { return }
        statusLabel.stringValue = text
        statusLabel.isHidden = text.isEmpty
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = (tableView.makeView(withIdentifier: Self.cellID, owner: nil) as? TwoLineCell) ?? TwoLineCell(leftInset: track == nil ? 4 : 16)
        cell.identifier = Self.cellID
        cell.configure(rows[row])
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isUpdating, rows.indices.contains(table.selectedRow) else { return }
        onSelect(table.selectedRow)
    }

    @objc private func rowClicked(_ sender: Any?) {
        // Re-clicking the selected row should navigate again.
        guard rows.indices.contains(table.clickedRow), table.clickedRow == table.selectedRow else { return }
        onSelect(table.clickedRow)
    }
}

/// Table view that reports the Delete key for the selected row.
private final class DeletableTableView: NSTableView {
    var onDelete: (Int) -> Void = { _ in }

    override func keyDown(with event: NSEvent) {
        let key = event.charactersIgnoringModifiers?.unicodeScalars.first.map { Int($0.value) }
        if (key == 0x7F || key == NSDeleteFunctionKey), selectedRow >= 0 {
            onDelete(selectedRow)
        } else {
            super.keyDown(with: event)
        }
    }
}

/// Title over secondary detail text.
private final class TwoLineCell: NSTableCellView {
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    init(leftInset: CGFloat) {
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: NSFont.systemFontSize)
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .secondaryLabelColor
        [title, detail].forEach { $0.lineBreakMode = .byTruncatingTail; $0.maximumNumberOfLines = 1 }
        let stack = NSStackView(views: [title, detail])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 1
        stack.pin(to: self, insets: NSEdgeInsets(top: 3, left: leftInset, bottom: 3, right: 4))
        textField = title
    }

    required init?(coder: NSCoder) { nil }

    func configure(_ row: ListRow) {
        title.stringValue = row.title
        detail.stringValue = row.detail
    }
}
