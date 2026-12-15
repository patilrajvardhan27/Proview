import AppKit

/// Constructs toolbar items with consistent labels, symbols and actions.
struct ToolbarItemFactory {
    weak var controller: DocumentWindowController?

    func button(_ id: NSToolbarItem.Identifier, label: String, symbol: String, action: Selector) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = label
        item.toolTip = label
        item.image = .toolbarSymbol(symbol, label)
        item.isBordered = true
        item.action = action
        return item
    }

    /// Side-by-side buttons that each send their own action through the responder chain.
    func momentaryGroup(_ id: NSToolbarItem.Identifier, label: String,
                        symbols: [(String, String)], actions: [Selector]) -> NSToolbarItemGroup {
        let items = zip(symbols, actions).enumerated().map { index, pair in
            button(NSToolbarItem.Identifier("\(id.rawValue).\(index)"), label: pair.0.1, symbol: pair.0.0, action: pair.1)
        }
        let group = NSToolbarItemGroup(itemIdentifier: id)
        group.subitems = items
        group.label = label
        // Collapses into a compact menu when the toolbar runs out of room.
        group.controlRepresentation = .automatic
        return group
    }

    func toolGroup(_ id: NSToolbarItem.Identifier, target: AnyObject, action: Selector) -> NSToolbarItemGroup {
        let tools = AnnotationTool.allCases
        let group = NSToolbarItemGroup(itemIdentifier: id, images: tools.map { $0.toolbarImage }, selectionMode: .selectOne,
                                       labels: tools.map(\.title), target: target, action: action)
        group.label = "Markup"
        group.controlRepresentation = .automatic
        group.subitems.enumerated().forEach { index, item in item.toolTip = tools[index].title }
        return group
    }

    func menuItem(_ id: NSToolbarItem.Identifier, label: String, symbol: String, menu: NSMenu) -> NSMenuToolbarItem {
        let item = NSMenuToolbarItem(itemIdentifier: id)
        item.label = label
        item.toolTip = label
        item.image = .toolbarSymbol(symbol, label)
        item.menu = menu
        item.showsIndicator = true
        return item
    }

    func pageItem(_ id: NSToolbarItem.Identifier, field: NSTextField, countLabel: NSTextField,
                  target: AnyObject, action: Selector) -> NSToolbarItem {
        field.alignment = .center
        field.target = target
        field.action = action
        field.toolTip = "Go to page"
        field.widthAnchor.constraint(equalToConstant: 52).isActive = true
        field.controlSize = .regular
        countLabel.alignment = .left
        countLabel.font = .systemFont(ofSize: NSFont.systemFontSize)
        let stack = NSStackView(views: [field, countLabel])
        stack.spacing = 6
        stack.alignment = .centerY
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 6)
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = "Page"
        item.view = stack
        return item
    }
}
