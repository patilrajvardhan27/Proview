import AppKit

/// Hosts the pane picker and the active pane. Hidden panes reload lazily.
final class SidebarViewController: NSViewController {
    private let session: ReaderSession
    private let picker: NSSegmentedControl
    private let container = NSView()
    private var panes: [SidebarPane: SidebarContent] = [:]
    private var stale = Set(SidebarPane.allCases)
    private(set) var current: SidebarPane = .thumbnails

    init(session: ReaderSession) {
        self.session = session
        picker = NSSegmentedControl(images: SidebarPane.allCases.map(\.image), trackingMode: .selectOne,
                                    target: nil, action: nil)
        super.init(nibName: nil, bundle: nil)
        picker.target = self
        picker.action = #selector(pickerChanged(_:))
        SidebarPane.allCases.forEach { picker.setToolTip($0.title, forSegment: $0.rawValue) }
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 600))
        // Blue-and-white theme: the sidebar floats as a rounded pale-blue card on the
        // window's blue-white background, with the chosen pane in the brand blue.
        view.wantsLayer = true
        view.layer?.backgroundColor = Theme.chrome.cgColor
        let card = ThemedCardView()
        card.fillColor = Theme.blueSoft
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        picker.segmentStyle = .automatic
        picker.selectedSegmentBezelColor = Theme.blue
        picker.translatesAutoresizingMaskIntoConstraints = false
        container.translatesAutoresizingMaskIntoConstraints = false
        card.contentView.addSubview(picker)
        card.contentView.addSubview(container)
        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            card.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            picker.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            picker.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            picker.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 8),
            container.topAnchor.constraint(equalTo: picker.bottomAnchor, constant: 8),
            container.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -4)
        ])
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        session.observe { [weak self] event in self?.handle(event) }
        show(.thumbnails)
    }

    func show(_ pane: SidebarPane) {
        current = pane
        picker.selectedSegment = pane.rawValue
        container.subviews.forEach { $0.removeFromSuperview() }
        let content = content(for: pane)
        content.view.pin(to: container)
        if stale.remove(pane) != nil { content.reload() }
        content.didShow()
    }

    private func handle(_ event: SessionEvent) {
        let affected = SidebarPane.allCases.filter { $0.isAffected(by: event) }
        stale.formUnion(affected)
        if affected.contains(current), panes[current] != nil {
            stale.remove(current)
            panes[current]?.reload()
        }
    }

    private func content(for pane: SidebarPane) -> SidebarContent {
        if let existing = panes[pane] { return existing }
        let created: SidebarContent
        switch pane {
        case .thumbnails: created = ThumbnailPane(session: session)
        case .outline: created = OutlinePane(session: session)
        case .annotations: created = AnnotationsPane(session: session)
        case .bookmarks: created = BookmarksPane(session: session)
        case .search: created = SearchPane(session: session)
        }
        panes[pane] = created
        return created
    }

    @objc private func pickerChanged(_ sender: NSSegmentedControl) {
        guard let pane = SidebarPane(rawValue: sender.selectedSegment) else { return }
        show(pane)
    }
}
