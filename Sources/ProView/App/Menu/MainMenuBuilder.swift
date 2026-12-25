import AppKit

/// Builds the menu bar in code (the app has no nib files).
enum MainMenuBuilder {
    private typealias C = DocumentWindowController
    private typealias F = MenuFactory

    static func build() -> NSMenu {
        let windowMenu = F.menu("Window", [
            F.item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
            F.item("Zoom", #selector(NSWindow.performZoom(_:))),
            F.separator,
            F.item("Welcome to ProView", #selector(AppDelegate.showWelcome(_:)), "1", [.shift, .command]),
            F.item("API Usage & Cost", #selector(AppDelegate.showUsage(_:))),
            F.separator,
            F.item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)))
        ])
        let helpMenu = F.menu("Help", [
            F.item("\(appName) Guide", #selector(AppDelegate.showGuide(_:)), "?"),
            F.item("Open Practice Document", #selector(AppDelegate.openPracticeDocument(_:))),
            F.separator,
            F.item("Set Up Question Search…", #selector(AppDelegate.showQuestionSearchSettings(_:)))
        ])
        NSApp.windowsMenu = windowMenu
        NSApp.helpMenu = helpMenu

        let menus: [(String, NSMenu)] = [
            ("", appMenu()), ("File", fileMenu()), ("Edit", editMenu()), ("View", viewMenu()),
            ("Go", goMenu()), ("Markup", markupMenu()), ("Pages", pagesMenu()),
            ("Window", windowMenu), ("Help", helpMenu)
        ]
        let bar = NSMenu()
        for (title, menu) in menus {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            menu.title = title.isEmpty ? appName : title
            item.submenu = menu
            bar.addItem(item)
        }
        return bar
    }

    private static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "ProView"
    }

    private static func appMenu() -> NSMenu {
        let services = F.submenu("Services", [])
        NSApp.servicesMenu = services.submenu
        return F.menu(appName, [
            F.item("About \(appName)", #selector(AppDelegate.showAbout(_:))),
            F.separator,
            F.item("Settings…", #selector(AppDelegate.showSettings(_:)), ","),
            F.separator, services, F.separator,
            F.item("Hide \(appName)", #selector(NSApplication.hide(_:)), "h"),
            F.item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.option, .command]),
            F.item("Show All", #selector(NSApplication.unhideAllApplications(_:))),
            F.separator,
            F.item("Quit \(appName)", #selector(NSApplication.terminate(_:)), "q")
        ])
    }

    private static func fileMenu() -> NSMenu {
        let recent = F.submenu("Open Recent", [
            F.item("Clear Menu", #selector(NSDocumentController.clearRecentDocuments(_:)))
        ])
        return F.menu("File", [
            F.item("Open…", #selector(NSDocumentController.openDocument(_:)), "o"),
            recent, F.separator,
            F.item("Close", #selector(NSWindow.performClose(_:)), "w"),
            F.item("Save", #selector(NSDocument.save(_:)), "s"),
            F.item("Duplicate", #selector(NSDocument.duplicate(_:)), "s", [.shift, .command]),
            F.item("Rename…", #selector(NSDocument.rename(_:))),
            F.item("Move To…", #selector(NSDocument.move(_:))),
            F.item("Revert to Saved", #selector(NSDocument.revertToSaved(_:))),
            F.item("Browse All Versions…", #selector(NSDocument.browseVersions(_:))),
            F.separator,
            F.item("Export as PDF…", #selector(NSDocument.saveTo(_:))),
            F.item("Export with Password…", #selector(C.exportWithPassword(_:))),
            F.item("Export Page as Image…", #selector(C.exportPageImage(_:))),
            F.item("Export Text…", #selector(C.exportText(_:))),
            F.item("Extract Pages…", #selector(C.extractPages(_:))),
            F.separator,
            F.item("Document Info", #selector(C.showDocumentInfo(_:)), "i"),
            F.separator,
            F.item("Page Setup…", #selector(NSDocument.runPageLayout(_:)), "p", [.shift, .command]),
            F.item("Print…", #selector(NSDocument.printDocument(_:)), "p")
        ])
    }

    private static func editMenu() -> NSMenu {
        F.menu("Edit", [
            F.item("Undo", Selector(("undo:")), "z"),
            F.item("Redo", Selector(("redo:")), "z", [.shift, .command]),
            F.separator,
            F.item("Cut", #selector(NSText.cut(_:)), "x"),
            F.item("Copy", #selector(NSText.copy(_:)), "c"),
            F.item("Paste", #selector(NSText.paste(_:)), "v"),
            F.item("Delete", #selector(ReaderPDFView.delete(_:))),
            F.item("Select All", #selector(NSText.selectAll(_:)), "a"),
            F.separator,
            F.submenu("Find", [
                F.item("Find…", #selector(C.findWords(_:)), "f"),
                F.item("Ask a Question…", #selector(C.askQuestion(_:)), "f", [.option, .command]),
                F.item("Find Next", #selector(C.findNextMatch(_:)), "g"),
                F.item("Find Previous", #selector(C.findPreviousMatch(_:)), "g", [.shift, .command])
            ]),
            F.submenu("Speech", [
                F.item("Read Aloud", #selector(C.readAloud(_:))),
                F.item("Stop Reading", #selector(C.stopReading(_:)))
            ])
        ])
    }
}
