import AppKit

/// Sidebar on the leading edge, document on the trailing edge.
///
/// Responsive like Apple's own apps: when the window becomes too narrow for both,
/// the sidebar steps aside so the page keeps its room, and returns when the window
/// is widened again, unless the person changed it by hand in between.
final class ReaderSplitViewController: NSSplitViewController {
    let sidebar: SidebarViewController
    let viewer: ViewerViewController
    private let sidebarItem: NSSplitViewItem

    /// Below this window width the sidebar hides itself; above `reopenWidth` it comes back.
    /// The gap between them keeps it from flickering while a window is resized.
    private static let collapseWidth: CGFloat = 720
    private static let reopenWidth: CGFloat = 860
    private var collapsedForWidth = false
    private var lastWidth: CGFloat = 0

    init(session: ReaderSession) {
        sidebar = SidebarViewController(session: session)
        viewer = ViewerViewController(session: session)
        sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        super.init(nibName: nil, bundle: nil)
        splitView = ThemedSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin

        sidebarItem.minimumThickness = 180
        sidebarItem.maximumThickness = 420
        sidebarItem.canCollapse = true
        addSplitViewItem(sidebarItem)

        let content = NSSplitViewItem(viewController: viewer)
        content.minimumThickness = 360
        content.titlebarSeparatorStyle = .none
        addSplitViewItem(content)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        splitView.autosaveName = "ReaderSidebarSplit"
        sidebarItem.isCollapsed = !AppPreferences.showsSidebar
    }

    var isSidebarCollapsed: Bool {
        get { sidebarItem.isCollapsed }
        set {
            collapsedForWidth = false
            setSidebarCollapsed(newValue)
        }
    }

    override func toggleSidebar(_ sender: Any?) {
        collapsedForWidth = false
        super.toggleSidebar(sender)
    }

    private func setSidebarCollapsed(_ collapsed: Bool) {
        guard sidebarItem.isCollapsed != collapsed else { return }
        let animate = !view.inLiveResize && view.window?.isVisible == true
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if animate {
            sidebarItem.animator().isCollapsed = collapsed
        } else {
            sidebarItem.isCollapsed = collapsed
        }
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        let width = view.bounds.width
        defer { lastWidth = width }
        guard AppPreferences.autoHidesSidebar, lastWidth > 0, width != lastWidth else { return }
        // Act only when the width crosses a threshold, so a manual choice made
        // at any given width is respected until the window is resized across it.
        // Changing the split during a layout pass is unsafe; do it right after.
        if width < Self.collapseWidth, lastWidth >= Self.collapseWidth, !sidebarItem.isCollapsed {
            collapsedForWidth = true
            DispatchQueue.main.async { [weak self] in self?.setSidebarCollapsed(true) }
        } else if width >= Self.reopenWidth, lastWidth < Self.reopenWidth, collapsedForWidth {
            collapsedForWidth = false
            DispatchQueue.main.async { [weak self] in self?.setSidebarCollapsed(false) }
        }
    }
}
