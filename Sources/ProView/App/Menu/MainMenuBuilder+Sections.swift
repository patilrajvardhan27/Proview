import AppKit

/// View, Go, Markup and Pages menus.
extension MainMenuBuilder {
    private typealias C = DocumentWindowController
    private typealias F = MenuFactory

    static func viewMenu() -> NSMenu {
        F.menu("View", [
            F.item("Show Sidebar", #selector(NSSplitViewController.toggleSidebar(_:)), "s", [.option, .command])
        ] + F.sidebarItems() + [F.separator] + F.layoutItems() + [
            F.separator,
            F.item("Actual Size", #selector(C.zoomToActualSize(_:)), "0"),
            F.item("Zoom to Fit", #selector(C.zoomToFit(_:)), "9"),
            F.item("Zoom to Width", #selector(C.zoomToFitWidth(_:)), "0", [.option, .command]),
            F.item("Zoom In", #selector(C.zoomInDocument(_:)), "="),
            F.item("Zoom Out", #selector(C.zoomOutDocument(_:)), "-"),
            F.separator,
            F.submenu("Appearance", F.appearanceItems()),
            F.separator,
            F.item("Show Toolbar", #selector(NSWindow.toggleToolbarShown(_:)), "t", [.option, .command]),
            F.item("Customize Toolbar…", #selector(NSWindow.runToolbarCustomizationPalette(_:))),
            F.separator,
            F.item("Slideshow", #selector(C.toggleSlideshow(_:)), "f", [.shift, .command]),
            F.item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.control, .command])
        ])
    }

    static func goMenu() -> NSMenu {
        F.menu("Go", [
            F.item("Previous Page", #selector(C.showPreviousPage(_:)), F.key(NSUpArrowFunctionKey), [.option, .command]),
            F.item("Next Page", #selector(C.showNextPage(_:)), F.key(NSDownArrowFunctionKey), [.option, .command]),
            F.item("First Page", #selector(C.showFirstPage(_:)), F.key(NSHomeFunctionKey), [.option, .command]),
            F.item("Last Page", #selector(C.showLastPage(_:)), F.key(NSEndFunctionKey), [.option, .command]),
            F.separator,
            F.item("Back", #selector(C.navigateBack(_:)), "["),
            F.item("Forward", #selector(C.navigateForward(_:)), "]"),
            F.separator,
            F.item("Go to Page…", #selector(C.goToPage(_:)), "g", [.option, .command]),
            F.item("Add Bookmark", #selector(C.toggleBookmark(_:)), "d")
        ])
    }

    static func markupMenu() -> NSMenu {
        F.menu("Markup", F.toolItems() + [
            F.separator,
            F.submenu("Color", F.colorItems()),
            F.separator,
            F.item("Delete Annotation", #selector(C.deleteSelectedAnnotation(_:)))
        ])
    }

    static func pagesMenu() -> NSMenu {
        F.menu("Pages", [
            F.item("Rotate Left", #selector(C.rotatePageLeft(_:)), "l"),
            F.item("Rotate Right", #selector(C.rotatePageRight(_:)), "r"),
            F.separator,
            F.item("Insert Blank Page", #selector(C.insertBlankPage(_:)), "n", [.option, .command]),
            F.item("Insert Pages from File…", #selector(C.insertPagesFromFile(_:))),
            F.item("Move Page Up", #selector(C.movePageUp(_:))),
            F.item("Move Page Down", #selector(C.movePageDown(_:))),
            F.item("Delete Page…", #selector(C.deleteCurrentPage(_:))),
            F.separator,
            F.item("Unlock for Editing…", #selector(C.unlockForEditing(_:)))
        ])
    }
}
