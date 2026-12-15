import AppKit

/// Builds the window toolbar and keeps its controls in sync with the session.
final class WindowToolbar: NSObject, NSToolbarDelegate, NSSearchFieldDelegate {
    let toolbar = NSToolbar(identifier: "ReaderToolbar")
    private let session: ReaderSession
    private weak var controller: DocumentWindowController?
    private let pageField = PageNumberField()
    private let pageCountLabel = NSTextField.secondaryLabel()
    private var toolGroup: NSToolbarItemGroup?
    private(set) var searchItem: NSSearchToolbarItem?

    init(session: ReaderSession, controller: DocumentWindowController) {
        self.session = session
        self.controller = controller
        super.init()
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = true
        toolbar.autosavesConfiguration = true
        session.observe { [weak self] _ in self?.refresh() }
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged(_:)),
                                               name: .PDFViewPageChanged, object: session.pdfView)
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged(_:)),
                                               name: ReaderSession.visiblePageDidChange, object: session)
    }

    func refresh() {
        let count = session.pageCount
        pageField.stringValue = count > 0 ? session.label(forPage: session.currentPageIndex) : ""
        pageCountLabel.stringValue = count > 0 ? "of \(count)" : ""
        pageField.isEnabled = count > 0
        toolGroup?.selectedIndex = session.tool.rawValue
        toolGroup?.isEnabled = session.canModify
        (searchItem?.searchField as? BusySearchField)?.setBusy(session.search.isSearching)
    }

    // MARK: NSToolbarDelegate

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.logo, .toggleSidebar, .sidebarTrackingSeparator, .navigation, .page, .flexibleSpace,
         .zoom, .layout, .tools, .flexibleSpace, .bookmark, .search]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar) + [.rotate, .space]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = makeItem(id)
        item?.visibilityPriority = Self.priority(of: id)
        return item
    }

    /// In a narrow window, low-priority items move into the overflow menu first,
    /// so paging and search stay within reach at every width.
    private static func priority(of id: NSToolbarItem.Identifier) -> NSToolbarItem.VisibilityPriority {
        switch id {
        case .search, .page, .logo: return .high
        case .navigation, .tools: return .standard
        case .zoom: return NSToolbarItem.VisibilityPriority(rawValue: NSToolbarItem.VisibilityPriority.standard.rawValue - 250)
        default: return .low
        }
    }

    /// Windows opened before the logo existed keep their saved toolbar, which lacks it.
    /// Add it to the front once; if the person later removes it, it stays removed.
    func addLogoIfNeeded() {
        let key = "ToolbarLogoAdded"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        if !toolbar.items.contains(where: { $0.itemIdentifier == .logo }) {
            toolbar.insertItem(withItemIdentifier: .logo, at: 0)
        }
    }

    /// The app icon at the start of the toolbar; clicking it opens About ProView.
    private func logoItem(_ id: NSToolbarItem.Identifier) -> NSToolbarItem {
        let icon = AppDelegate.logo.copy() as? NSImage ?? NSImage()
        icon.size = NSSize(width: 26, height: 26)
        let button = NSButton(image: icon, target: nil, action: #selector(AppDelegate.showAbout(_:)))
        button.isBordered = false
        button.imageScaling = .scaleProportionallyUpOrDown
        button.setAccessibilityLabel("About ProView")
        button.toolTip = "About ProView"
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 28),
            button.heightAnchor.constraint(equalToConstant: 28)
        ])
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = "ProView"
        item.view = button
        item.isNavigational = true
        return item
    }

    private func makeItem(_ id: NSToolbarItem.Identifier) -> NSToolbarItem? {
        let factory = ToolbarItemFactory(controller: controller)
        switch id {
        case .logo:
            return logoItem(id)
        case .navigation:
            return factory.momentaryGroup(id, label: "Page", symbols: [("chevron.up", "Previous Page"),
                                                                     ("chevron.down", "Next Page")],
                                          actions: [#selector(DocumentWindowController.showPreviousPage(_:)),
                                                    #selector(DocumentWindowController.showNextPage(_:))])
        case .zoom:
            return factory.momentaryGroup(id, label: "Zoom", symbols: [("minus.magnifyingglass", "Zoom Out"),
                                                                     ("plus.magnifyingglass", "Zoom In")],
                                          actions: [#selector(DocumentWindowController.zoomOutDocument(_:)),
                                                    #selector(DocumentWindowController.zoomInDocument(_:))])
        case .page:
            return factory.pageItem(id, field: pageField, countLabel: pageCountLabel, target: self,
                                    action: #selector(pageEntered(_:)))
        case .layout:
            return factory.menuItem(id, label: "View", symbol: "rectangle.split.2x1", menu: MenuFactory.layoutMenu())
        case .tools:
            let group = factory.toolGroup(id, target: self, action: #selector(toolPicked(_:)))
            toolGroup = group
            refresh()
            return group
        case .bookmark:
            return factory.button(id, label: "Bookmark", symbol: "bookmark",
                                  action: #selector(DocumentWindowController.toggleBookmark(_:)))
        case .rotate:
            return factory.button(id, label: "Rotate", symbol: "rotate.left",
                                  action: #selector(DocumentWindowController.rotatePageLeft(_:)))
        case .search:
            let item = NSSearchToolbarItem(itemIdentifier: id)
            item.searchField = BusySearchField()
            item.searchField.delegate = self
            item.searchField.target = self
            item.searchField.action = #selector(searchChanged(_:))
            searchItem = item
            applySearchMode()
            return item
        default:
            return nil
        }
    }

    // MARK: Actions

    @objc private func toolPicked(_ sender: NSToolbarItemGroup) {
        guard let tool = AnnotationTool(rawValue: sender.selectedIndex) else { return }
        session.tool = tool
    }

    @objc private func pageEntered(_ sender: NSTextField) {
        controller?.goToPage(matching: sender.stringValue)
        refresh()
    }

    @objc private func searchChanged(_ sender: NSSearchField) {
        switch searchMode {
        case .words: controller?.search(for: sender.stringValue)
        case .question: controller?.ask(sender.stringValue)
        }
    }

    // MARK: Search mode

    private(set) var searchMode = SearchMode.initial

    func setSearchMode(_ mode: SearchMode) {
        guard mode != searchMode else { return }
        searchMode = mode
        session.cancelQuestion()
        session.search.clear()
        applySearchMode()
    }

    @objc private func searchModePicked(_ sender: NSMenuItem) {
        SearchMode(rawValue: sender.tag).map(setSearchMode)
    }

    /// Words search as you type; questions are sent only when Return is pressed.
    private func applySearchMode() {
        guard let field = searchItem?.searchField else { return }
        field.placeholderString = searchMode == .question ? "Ask a question" : "Find words"
        field.sendsWholeSearchString = searchMode == .question
        let menu = NSMenu(title: "Search Mode")
        for (title, mode) in [("Find Words", SearchMode.words), ("Ask a Question", SearchMode.question)] {
            let item = NSMenuItem(title: title, action: #selector(searchModePicked(_:)), keyEquivalent: "")
            item.target = self
            item.tag = mode.rawValue
            item.state = mode == searchMode ? .on : .off
            menu.addItem(item)
        }
        field.searchMenuTemplate = menu
    }

    /// Emptying the field (by deleting, or with the clear button) stops any answer
    /// in progress and removes its highlights, ready for the next question.
    /// Question mode sends only on Return, so deleting text needs handling here.
    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField, field === searchItem?.searchField,
              field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !session.search.query.isEmpty || session.search.isSearching else { return }
        session.cancelQuestion()
        session.search.clear()
    }

    @objc private func pageChanged(_ notification: Notification) {
        refresh()
    }

    /// Return finds the next match; Shift-Return the previous one. In question mode a
    /// changed question is sent instead of stepping through the previous answers.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)), !session.search.matches.isEmpty else { return false }
        if searchMode == .question {
            let typed = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard typed == session.search.query, !session.search.isSearching else { return false }
        }
        let backwards = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
        session.stepSearch(forward: !backwards)
        return true
    }
}

extension NSToolbarItem.Identifier {
    static let logo = Self("logo")
    static let navigation = Self("navigation")
    static let page = Self("page")
    static let zoom = Self("zoom")
    static let layout = Self("layout")
    static let tools = Self("tools")
    static let bookmark = Self("bookmark")
    static let rotate = Self("rotate")
    static let search = Self("search")
}
