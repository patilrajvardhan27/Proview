import AppKit

/// The kinds of content the sidebar can show.
enum SidebarPane: Int, CaseIterable {
    case thumbnails, outline, annotations, bookmarks, search

    var title: String {
        switch self {
        case .thumbnails: return "Thumbnails"
        case .outline: return "Table of Contents"
        case .annotations: return "Annotations"
        case .bookmarks: return "Bookmarks"
        case .search: return "Search Results"
        }
    }

    var image: NSImage {
        switch self {
        case .thumbnails: return .symbol("square.grid.2x2", title)
        case .outline: return .symbol("list.bullet.indent", title)
        case .annotations: return .symbol("highlighter", title)
        case .bookmarks: return .symbol("bookmark", title)
        case .search: return .symbol("magnifyingglass", title)
        }
    }

    /// Which session events make this pane's content stale.
    func isAffected(by event: SessionEvent) -> Bool {
        switch (self, event) {
        case (_, .documentLoaded): return true
        case (.thumbnails, .pagesChanged), (.outline, .pagesChanged): return true
        case (.annotations, .annotationsChanged), (.annotations, .pagesChanged): return true
        case (.bookmarks, .bookmarksChanged), (.bookmarks, .pagesChanged): return true
        case (.search, .searchUpdated): return true
        default: return false
        }
    }
}

/// A sidebar pane: a view plus a way to rebuild its content.
protocol SidebarContent: AnyObject {
    var view: NSView { get }
    func reload()
    /// Called each time the pane is put on screen, to catch up with what changed while hidden.
    func didShow()
}

extension SidebarContent {
    func didShow() {}
}
