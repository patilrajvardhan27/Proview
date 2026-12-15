import AppKit

/// Small helpers and the menus shared by the menu bar and the toolbar.
enum MenuFactory {
    typealias Controller = DocumentWindowController

    static func item(_ title: String, _ action: Selector?, _ key: String = "",
                     _ modifiers: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = key.isEmpty ? [] : modifiers
        item.tag = tag
        return item
    }

    static func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
        let menu = NSMenu(title: title)
        items.forEach(menu.addItem)
        return menu
    }

    static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu(title, items)
        return item
    }

    static var separator: NSMenuItem { .separator() }

    /// Character for a function key such as Home or an arrow.
    static func key(_ code: Int) -> String {
        UnicodeScalar(code).map { String(Character($0)) } ?? ""
    }

    // MARK: Shared sections

    static func layoutItems() -> [NSMenuItem] {
        DisplayLayout.allCases.map {
            item($0.title, #selector(Controller.setDisplayLayout(_:)), "\($0.rawValue + 1)", tag: $0.rawValue)
        } + [separator] + DisplayOption.allCases.map {
            item($0.title, #selector(Controller.toggleDisplayOption(_:)), tag: $0.rawValue)
        }
    }

    static func layoutMenu() -> NSMenu { menu("Layout", layoutItems()) }

    static func colorItems() -> [NSMenuItem] {
        AnnotationColor.allCases.map {
            let entry = item($0.title, #selector(Controller.selectAnnotationColor(_:)), tag: $0.rawValue)
            entry.image = $0.swatch
            return entry
        }
    }

    static func toolItems() -> [NSMenuItem] {
        let keys: [AnnotationTool: String] = [.select: "a", .highlight: "h", .underline: "u", .strikeOut: "k",
                                              .note: "n", .text: "t", .ink: "p", .rectangle: "r", .oval: "o"]
        return AnnotationTool.allCases.map {
            let entry = item($0.title, #selector(Controller.selectAnnotationTool(_:)), keys[$0] ?? "",
                             [.control, .command], tag: $0.rawValue)
            entry.image = $0.image
            return entry
        }
    }

    static func appearanceItems() -> [NSMenuItem] {
        ReadingAppearance.allCases.map {
            item($0.title, #selector(Controller.setReadingAppearance(_:)), tag: $0.rawValue)
        }
    }

    static func sidebarItems() -> [NSMenuItem] {
        SidebarPane.allCases.map {
            item($0.title, #selector(Controller.showSidebarPane(_:)), "\($0.rawValue + 1)",
                 [.option, .command], tag: $0.rawValue)
        }
    }
}
