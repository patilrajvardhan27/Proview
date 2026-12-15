import AppKit
import ReaderCore

/// ProView ▸ Settings: a standard Mac settings window with one toolbar tab per area.
/// Every control writes `AppPreferences` immediately; there is no Apply button.
final class SettingsWindowController: NSWindowController {
    static let shared = SettingsWindowController()

    private let tabs = SettingsTabViewController()

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: SettingsPane.width, height: 240),
                              styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.contentViewController = tabs
        window.setContentSize(tabs.selectedPaneSize)
    }

    required init?(coder: NSCoder) { nil }

    override func showWindow(_ sender: Any?) {
        tabs.refreshPanes()
        if window?.isVisible != true { window?.center() }
        super.showWindow(sender)
    }

    /// Opens Settings at the Usage tab (API usage and estimated cost).
    @objc func showUsage(_ sender: Any?) {
        showWindow(sender)
        tabs.select(UsageSettingsPane.self)
    }

    /// Opens Settings at the Question Search tab, e.g. when a key is missing.
    func showQuestionSearch(_ sender: Any?) {
        showWindow(sender)
        tabs.select(QuestionSearchSettingsPane.self)
    }
}

// MARK: - Tabs

private final class SettingsTabViewController: NSTabViewController {
    private static let selectedKey = "settingsSelectedTab"
    private var panes: [SettingsPane] = []

    init() {
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        transitionOptions = [.crossfade, .allowUserInteraction]
        canPropagateSelectedChildViewControllerTitle = true
        panes = [GeneralSettingsPane(), ViewingSettingsPane(), WordSettingsPane(), QuestionSearchSettingsPane(), UsageSettingsPane()]
        for pane in panes {
            let item = NSTabViewItem(viewController: pane)
            item.label = pane.title ?? ""
            item.image = pane.symbol
            item.identifier = String(describing: type(of: pane))
            addTabViewItem(item)
        }
        let saved = UserDefaults.standard.integer(forKey: Self.selectedKey)
        selectedTabViewItemIndex = panes.indices.contains(saved) ? saved : 0
    }

    required init?(coder: NSCoder) { nil }

    var selectedPaneSize: NSSize {
        panes.indices.contains(selectedTabViewItemIndex) ? panes[selectedTabViewItemIndex].fittingSize : .zero
    }

    func refreshPanes() { panes.forEach { $0.refresh() } }

    func select<Pane: SettingsPane>(_ type: Pane.Type) {
        if let index = panes.firstIndex(where: { $0 is Pane }) { selectedTabViewItemIndex = index }
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        UserDefaults.standard.set(selectedTabViewItemIndex, forKey: Self.selectedKey)
        guard let pane = tabViewItem?.viewController as? SettingsPane else { return }
        pane.refresh()
        resizeWindow(toFit: pane)
        view.window?.makeFirstResponder(pane.initialFirstResponder)
    }

    /// Grows or shrinks the window around the pane, keeping its top edge fixed.
    private func resizeWindow(toFit pane: SettingsPane) {
        guard let window = view.window else { return }
        let content = pane.fittingSize
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: content))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        let animate = window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(frame, display: true, animate: animate)
    }
}

// MARK: - Pane base

/// One settings tab: right-aligned labels beside their controls, Mac-style.
class SettingsPane: NSViewController {
    static let width: CGFloat = 560
    private let grid = NSGridView()

    var symbol: NSImage? { nil }
    var initialFirstResponder: NSView? { nil }

    override func loadView() {
        view = NSView()
        grid.rowSpacing = 10
        grid.columnSpacing = 10
        grid.rowAlignment = .firstBaseline
        grid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(grid)
        // At most as tall as the view: the grid keeps its natural row spacing while
        // the window animates between tabs of different heights.
        let bottom = grid.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -24)
        NSLayoutConstraint.activate([
            view.widthAnchor.constraint(equalToConstant: Self.width),
            grid.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -32),
            bottom
        ])
        build()
        if grid.numberOfColumns == 2 {
            grid.column(at: 0).xPlacement = .trailing
            grid.column(at: 0).width = 150
            grid.column(at: 1).xPlacement = .leading
        }
        refresh()
    }

    /// Content height for the window: the grid plus its margins.
    var fittingSize: NSSize {
        _ = view
        view.layoutSubtreeIfNeeded()
        return NSSize(width: Self.width, height: ceil(grid.fittingSize.height) + 48)
    }

    /// Subclasses add their rows here.
    func build() {}

    /// Subclasses copy current values into their controls here.
    func refresh() {}

    // MARK: Row builders

    func addRow(_ label: String, _ views: NSView...) {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        let title = NSTextField(labelWithString: label.isEmpty ? "" : label + ":")
        title.alignment = .right
        grid.addRow(with: [title, views.count == 1 ? views[0] : stack])
    }

    /// Secondary text under the control above it.
    func addCaption(_ text: String) {
        let caption = NSTextField(wrappingLabelWithString: text)
        caption.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        caption.textColor = .secondaryLabelColor
        caption.preferredMaxLayoutWidth = Self.width - 32 - 150 - 10 - 32
        let row = grid.addRow(with: [NSGridCell.emptyContentView, caption])
        row.topPadding = -4
    }

    /// The app's logo, name and version, across both columns at the top of a pane.
    func addAppHeader() {
        let icon = NSImageView(image: AppDelegate.logo)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityLabel("ProView logo")
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 64),
            icon.heightAnchor.constraint(equalToConstant: 64)
        ])
        let name = NSTextField(labelWithString: Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "ProView")
        name.font = .systemFont(ofSize: 20, weight: .semibold)
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String
        let build = info?["CFBundleVersion"] as? String
        let detail = NSTextField(labelWithString: version.map { v in
            "Version \(v)" + (build.map { $0 == v ? "" : " (\($0))" } ?? "")
        } ?? "PDF reader and annotator")
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .secondaryLabelColor
        let text = NSStackView(views: [name, detail])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 2
        let header = NSStackView(views: [icon, text])
        header.spacing = 14
        header.alignment = .centerY
        let row = grid.addRow(with: [header, NSGridCell.emptyContentView])
        row.mergeCells(in: NSRange(location: 0, length: 2))
        row.cell(at: 0).xPlacement = .center
        row.cell(at: 0).rowAlignment = .none
        row.yPlacement = .center
        row.bottomPadding = 4
        addSeparator()
    }

    /// A hairline between groups of settings, as in System Settings.
    func addSeparator() {
        let line = NSBox()
        line.boxType = .separator
        let row = grid.addRow(with: [line, NSGridCell.emptyContentView])
        row.mergeCells(in: NSRange(location: 0, length: 2))
        row.topPadding = 6
        row.bottomPadding = 6
        row.cell(at: 0).xPlacement = .fill
    }

    func checkbox(_ title: String, _ action: Selector) -> NSButton {
        NSButton(checkboxWithTitle: title, target: self, action: action)
    }

    func popUp(_ titles: [String], _ action: Selector) -> NSPopUpButton {
        let button = NSPopUpButton(frame: .zero, pullsDown: false)
        button.addItems(withTitles: titles)
        button.target = self
        button.action = action
        return button
    }
}

// MARK: - General

private final class GeneralSettingsPane: SettingsPane {
    private lazy var restore = checkbox("Return to the page you were reading", #selector(changed(_:)))
    private lazy var welcome = checkbox("Show the welcome window at launch", #selector(changed(_:)))
    private lazy var sidebar = checkbox("Show the sidebar in new windows", #selector(changed(_:)))
    private lazy var autoHide = checkbox("Hide the sidebar when a window is narrow", #selector(changed(_:)))
    private lazy var indicator = checkbox("Show the page number while scrolling", #selector(changed(_:)))
    private lazy var sectionIndicator = checkbox("Show the section name beside the scroller",
                                                 #selector(changed(_:)))
    private lazy var keepHistory = checkbox("Keep a history of searches", #selector(changed(_:)))
    private lazy var showHistory = NSButton(title: "Show Search History…", target: self,
                                            action: #selector(openHistory(_:)))
    private lazy var forget = NSButton(title: "Forget Reading Positions and Bookmarks…", target: self,
                                       action: #selector(forgetHistory(_:)))

    override var symbol: NSImage? { .symbol("gearshape", "General") }

    override init(nibName: NSNib.Name?, bundle: Bundle?) {
        super.init(nibName: nil, bundle: nil)
        title = "General"
    }

    required init?(coder: NSCoder) { nil }

    override func build() {
        addAppHeader()
        addRow("Opening documents", restore, welcome)
        addRow("Sidebar", sidebar, autoHide)
        addRow("Scrolling", indicator, sectionIndicator)
        addSeparator()
        addRow("Search history", keepHistory, showHistory)
        addCaption("Words you find and questions you ask, kept on this Mac only.")
        addRow("Reading history", forget)
        addCaption("Positions and bookmarks are kept on this Mac only, under a code made from each file’s "
                   + "location rather than its name.")
    }

    override func refresh() {
        restore.state = AppPreferences.restoresPosition ? .on : .off
        welcome.state = AppPreferences.showsWelcome ? .on : .off
        sidebar.state = AppPreferences.showsSidebar ? .on : .off
        autoHide.state = AppPreferences.autoHidesSidebar ? .on : .off
        indicator.state = AppPreferences.showsPageIndicator ? .on : .off
        keepHistory.state = AppPreferences.keepsSearchHistory ? .on : .off
        sectionIndicator.state = AppPreferences.showsSectionIndicator ? .on : .off
        forget.isEnabled = DocumentStateStore.shared.hasStoredState
    }

    @objc private func changed(_ sender: NSButton) {
        let on = sender.state == .on
        switch sender {
        case restore: AppPreferences.restoresPosition = on
        case welcome: AppPreferences.showsWelcome = on
        case sidebar: AppPreferences.showsSidebar = on
        case autoHide: AppPreferences.autoHidesSidebar = on
        case indicator: AppPreferences.showsPageIndicator = on
        case sectionIndicator: AppPreferences.showsSectionIndicator = on
        case keepHistory: AppPreferences.keepsSearchHistory = on
        default: break
        }
    }

    @objc private func openHistory(_ sender: Any?) {
        SearchHistoryWindowController.shared.show()
    }

    @objc private func forgetHistory(_ sender: Any?) {
        guard let window = view.window else { return }
        let alert = NSAlert()
        alert.messageText = "Forget all reading positions and bookmarks?"
        alert.informativeText = "Documents will open at the first page. Documents that are open now "
            + "start remembering again as you read. This can’t be undone."
        alert.addButton(withTitle: "Forget")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            DocumentStateStore.shared.removeAll()
            NotificationCenter.default.post(name: AppPreferences.readingHistoryCleared, object: nil)
            self?.refresh()
        }
    }
}

// MARK: - Viewing

private final class ViewingSettingsPane: SettingsPane {
    private lazy var appearance = popUp(AppearancePreference.allCases.map(\.title), #selector(changed(_:)))
    private lazy var layout = popUp(DisplayLayout.allCases.map(\.title), #selector(changed(_:)))
    private lazy var zoom = popUp(ZoomPreference.allCases.map(\.title), #selector(changed(_:)))
    private lazy var gaps = checkbox("Show space between pages", #selector(changed(_:)))

    override var symbol: NSImage? { .symbol("doc.text.magnifyingglass", "Viewing") }

    override init(nibName: NSNib.Name?, bundle: Bundle?) {
        super.init(nibName: nil, bundle: nil)
        title = "Viewing"
    }

    required init?(coder: NSCoder) { nil }

    override func build() {
        addRow("Appearance", appearance)
        addCaption("Night inverts page colours for reading in the dark. Match System uses Night "
                   + "while your Mac is in Dark Mode.")
        addSeparator()
        addRow("Page layout", layout)
        addRow("Zoom", zoom)
        addCaption("Used for documents you open from now on. Change an open document from the View menu.")
        addRow("Pages", gaps)
    }

    override func refresh() {
        appearance.selectItem(at: AppPreferences.appearance.rawValue)
        layout.selectItem(at: AppPreferences.layout.rawValue)
        zoom.selectItem(at: AppPreferences.zoom.rawValue)
        gaps.state = AppPreferences.showsPageGaps ? .on : .off
    }

    @objc private func changed(_ sender: NSControl) {
        switch sender {
        case appearance: AppearancePreference(rawValue: appearance.indexOfSelectedItem).map { AppPreferences.appearance = $0 }
        case layout: DisplayLayout(rawValue: layout.indexOfSelectedItem).map { AppPreferences.layout = $0 }
        case zoom: ZoomPreference(rawValue: zoom.indexOfSelectedItem).map { AppPreferences.zoom = $0 }
        case gaps: AppPreferences.showsPageGaps = gaps.state == .on
        default: break
        }
    }
}

// MARK: - Word documents

private final class WordSettingsPane: SettingsPane {
    private lazy var pictures = checkbox("Show pictures", #selector(changed(_:)))
    private lazy var paper = popUp(PaperPreference.allCases.map(\.title), #selector(changed(_:)))

    override var symbol: NSImage? { .symbol("doc.richtext", "Word Documents") }

    override init(nibName: NSNib.Name?, bundle: Bundle?) {
        super.init(nibName: nil, bundle: nil)
        title = "Word Documents"
    }

    required init?(coder: NSCoder) { nil }

    override func build() {
        addRow("Pictures", pictures)
        addCaption("Pictures stored in .docx files are shown where Word places them. Pictures linked "
                   + "from the web are never downloaded.")
        addRow("Paper size", paper)
        addCaption("Word documents open as PDF pages laid out on this paper. Changes apply the next "
                   + "time you open a Word document.")
    }

    override func refresh() {
        pictures.state = AppPreferences.includesWordPictures ? .on : .off
        paper.selectItem(at: AppPreferences.wordPaper.rawValue)
    }

    @objc private func changed(_ sender: NSControl) {
        switch sender {
        case pictures: AppPreferences.includesWordPictures = pictures.state == .on
        case paper: PaperPreference(rawValue: paper.indexOfSelectedItem).map { AppPreferences.wordPaper = $0 }
        default: break
        }
    }
}

// MARK: - Question search

private final class QuestionSearchSettingsPane: SettingsPane {
    private lazy var providerPopUp = popUp([], #selector(providerChanged(_:)))
    private lazy var info = NSButton(image: .symbol("info.circle", "How to get an API key"),
                                     target: self, action: #selector(openKeyGuide(_:)))
    private let statusIcon = NSImageView()
    private let statusText = NSTextField(labelWithString: "")
    private let keyField = NSSecureTextField()
    private lazy var modelPopUp = popUp([], #selector(modelPicked(_:)))
    /// For a model that isn't listed; shown only when "Custom model…" is chosen.
    private let modelField = NSTextField()
    private static let customTag = -1
    private lazy var save = NSButton(title: "Save", target: self, action: #selector(saveKey(_:)))
    private lazy var remove = NSButton(title: "Remove Key…", target: self, action: #selector(removeKey(_:)))
    private lazy var reveal = NSButton(title: "Show", target: self, action: #selector(toggleReveal(_:)))
    private lazy var sendOnOpen = NSButton(checkboxWithTitle: "Send each document to the AI when it opens",
                                           target: self, action: #selector(sendOnOpenChanged(_:)))
    private lazy var usage = NSButton(title: "Show Usage & Cost", target: self, action: #selector(showUsage(_:)))
    private var isRevealed = false
    private let feedback = NSTextField(labelWithString: "")
    private let about = NSTextField(wrappingLabelWithString: "")

    /// The platform shown: the one question search uses.
    private var provider: AIProvider { AppPreferences.questionProvider }

    override var symbol: NSImage? { .symbol("sparkles", "Question Search") }
    override var initialFirstResponder: NSView? { keyField }

    override init(nibName: NSNib.Name?, bundle: Bundle?) {
        super.init(nibName: nil, bundle: nil)
        title = "Question Search"
    }

    required init?(coder: NSCoder) { nil }

    override func build() {
        info.isBordered = false
        info.imagePosition = .imageOnly
        info.contentTintColor = .secondaryLabelColor
        info.setAccessibilityLabel("How to get an API key")
        let platform = NSStackView(views: [providerPopUp, info])
        platform.spacing = 6
        addRow("AI platform", platform)
        addCaption("Each platform keeps its own key. Platforms with a saved key show a filled tick. "
                   + "Use ⓘ to open the platform’s guide to getting a key.")

        statusIcon.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        reveal.bezelStyle = .inline
        reveal.controlSize = .small
        let status = NSStackView(views: [statusIcon, statusText, reveal])
        status.spacing = 6
        addRow("API key", status)

        keyField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        keyField.target = self
        keyField.action = #selector(saveKey(_:))
        save.keyEquivalent = "\r"
        let entry = NSStackView(views: [keyField, save])
        entry.spacing = 8
        feedback.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        feedback.textColor = .secondaryLabelColor
        // A hidden view in a stack takes no space, so the row only grows when there is news.
        addRow("New key", entry, feedback)
        addRow("", remove)
        addRow("Usage", usage)
        addCaption("Opens the Usage tab: tokens each question used and, for Claude models, an estimated cost.")

        modelField.widthAnchor.constraint(equalToConstant: 220).isActive = true
        modelField.target = self
        modelField.action = #selector(modelChanged(_:))
        modelField.delegate = self
        modelField.placeholderString = "Model name, e.g. from the platform’s docs"
        addRow("Model", modelPopUp, modelField)
        addCaption("The first model is recommended for question search. Choose Custom model… to type "
                   + "another model name from the same platform.")
        addRow("When opening", sendOnOpen)
        addCaption("With a saved key, ProView sends the document’s text right away, with no confirmation, so "
                   + "the first answer comes faster (Claude caches it). This uses tokens each time a document "
                   + "opens. Documents that forbid copying are never sent.")
        addSeparator()
        about.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        about.textColor = .secondaryLabelColor
        about.preferredMaxLayoutWidth = Self.width - 32 - 150 - 10 - 32
        addRow("How it works", NSTextField(labelWithString: "Press ⌥⌘F, type a question and press Return."), about)
    }

    override func refresh() {
        sendOnOpen.state = AppPreferences.sendsDocumentsOnOpen ? .on : .off
        isRevealed = false
        keyField.stringValue = ""
        feedback.stringValue = ""
        feedback.isHidden = true
        fillProviders()
        fillModels()
        updateStatus()
    }

    private func fillProviders() {
        providerPopUp.removeAllItems()
        for option in AIProvider.allCases {
            providerPopUp.addItem(withTitle: "\(option.title) (\(option.company))")
            let item = providerPopUp.lastItem
            item?.tag = AIProvider.allCases.firstIndex(of: option) ?? 0
            let saved = KeychainStore.hasKey(for: option)
            item?.image = .symbol(saved ? "checkmark.circle.fill" : "circle", saved ? "Key saved" : "No key")
        }
        providerPopUp.selectItem(withTag: AIProvider.allCases.firstIndex(of: provider) ?? 0)
    }

    @objc private func providerChanged(_ sender: NSPopUpButton) {
        let all = AIProvider.allCases
        guard all.indices.contains(sender.selectedTag()) else { return }
        AppPreferences.questionProvider = all[sender.selectedTag()]
        refresh()
    }

    /// Opens the provider's own guide; these addresses are fixed in the app, not taken from a document.
    @objc private func openKeyGuide(_ sender: Any?) {
        NSWorkspace.shared.open(provider.keyGuide)
    }

    @objc private func sendOnOpenChanged(_ sender: NSButton) {
        AppPreferences.sendsDocumentsOnOpen = sender.state == .on
    }

    @objc private func modelChanged(_ sender: Any?) {
        AppPreferences.setQuestionModel(modelField.stringValue, for: provider)
        // A cleared or listed name means a listed model: show it, not "Custom model…".
        let typed = modelField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if typed.isEmpty || provider.models.contains(where: { $0.id == typed }) { fillModels() }
    }

    /// Lists the platform's models, selecting the saved one, or Custom when it isn't listed.
    private func fillModels() {
        let models = provider.models
        let saved = AppPreferences.questionModel(for: provider)
        modelPopUp.removeAllItems()
        for (index, model) in models.enumerated() {
            var title = model.name
            if index == 0 { title += " (recommended)" } else if let note = model.note { title += " – \(note)" }
            modelPopUp.addItem(withTitle: title)
            modelPopUp.lastItem?.tag = index
            modelPopUp.lastItem?.toolTip = model.id
        }
        modelPopUp.menu?.addItem(.separator())
        modelPopUp.addItem(withTitle: "Custom model…")
        modelPopUp.lastItem?.tag = Self.customTag

        let listed = saved.isEmpty ? 0 : models.firstIndex { $0.id == saved }
        modelPopUp.selectItem(withTag: listed ?? Self.customTag)
        modelField.stringValue = listed == nil ? saved : ""
        modelField.isHidden = listed != nil
    }

    @objc private func modelPicked(_ sender: NSPopUpButton) {
        let models = provider.models
        if sender.selectedTag() == Self.customTag {
            modelField.isHidden = false
            view.window?.makeFirstResponder(modelField)
            return
        }
        guard models.indices.contains(sender.selectedTag()) else { return }
        modelField.isHidden = true
        modelField.stringValue = ""
        // The recommended model is stored as "default", so it follows future updates.
        AppPreferences.setQuestionModel(sender.selectedTag() == 0 ? "" : models[sender.selectedTag()].id, for: provider)
    }

    private func updateStatus() {
        let saved = KeychainStore.hasKey(for: provider)
        if !saved { isRevealed = false }
        keyField.placeholderString = provider.keyPlaceholder
        info.toolTip = "How to get a \(provider.title) API key"
        about.stringValue = "ProView sends the document’s text and your question to \(provider.company) with your own "
            + "key, then highlights the passages that answer it and adds a one-line answer, starting with *, at "
            + "the bottom of that page. With a key saved there is no confirmation step; documents that "
            + "forbid copying are never sent. ⌘F is plain word search: it only "
            + "highlights text and never sends anything. Create a key at \(provider.keyPage)."
        reveal.isHidden = !saved
        reveal.title = isRevealed ? "Hide" : "Show"
        statusIcon.image = .symbol(saved ? "checkmark.circle.fill" : "circle.dashed", saved ? "Saved" : "Not set")
        statusIcon.contentTintColor = saved ? .systemGreen : .tertiaryLabelColor
        statusText.stringValue = !saved ? "Not set"
            : isRevealed ? (KeychainStore.loadKey(for: provider) ?? "") : "Saved in your keychain (this Mac only)"
        statusText.font = isRevealed ? .monospacedSystemFont(ofSize: 11, weight: .regular) : .systemFont(ofSize: NSFont.systemFontSize)
        statusText.isSelectable = isRevealed
        statusText.lineBreakMode = .byTruncatingMiddle
        statusText.textColor = saved ? .labelColor : .secondaryLabelColor
        remove.isEnabled = saved
    }

    private func show(_ message: String) {
        feedback.stringValue = message
        feedback.isHidden = false
    }

    @objc private func saveKey(_ sender: Any?) {
        let key = keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        guard key.allSatisfy({ $0.isASCII && !$0.isWhitespace }) else {
            show("That doesn’t look like an API key. Paste the whole key, without spaces.")
            NSSound.beep()
            return
        }
        keyField.stringValue = ""
        show(KeychainStore.save(key, for: provider) ? "\(provider.title) key saved." : "The keychain couldn’t save the key.")
        fillProviders()
        updateStatus()
    }

    @objc private func showUsage(_ sender: Any?) {
        SettingsWindowController.shared.showUsage(sender)
    }

    /// Shows the saved key (read from this Mac's keychain) so it can be checked or copied.
    @objc private func toggleReveal(_ sender: Any?) {
        isRevealed.toggle()
        updateStatus()
    }

    @objc private func removeKey(_ sender: Any?) {
        guard let window = view.window else { return }
        let alert = NSAlert()
        let provider = provider
        alert.messageText = "Remove the \(provider.title) API key?"
        alert.informativeText = "Question search can’t use \(provider.title) until you add a key again."
        alert.addButton(withTitle: "Remove")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        alert.beginSheetModal(for: window) { [weak self] response in
            guard response == .alertFirstButtonReturn else { return }
            KeychainStore.deleteKey(for: provider)
            self?.show("Key removed.")
            self?.fillProviders()
            self?.updateStatus()
        }
    }
}

extension QuestionSearchSettingsPane: NSTextFieldDelegate {
    /// Saves the model when the field loses focus, not only on Return.
    func controlTextDidEndEditing(_ notification: Notification) {
        guard notification.object as? NSTextField === modelField else { return }
        modelChanged(nil)
    }
}
