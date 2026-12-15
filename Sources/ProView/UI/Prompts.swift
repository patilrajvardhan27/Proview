import AppKit

/// Sheet-based alerts and input prompts shared by every feature.
enum Prompts {
    /// Shows an informational or error message.
    static func inform(_ title: String, _ message: String = "", style: NSAlert.Style = .informational,
                       in window: NSWindow?) async {
        let alert = makeAlert(title, message, style: style, buttons: ["OK"])
        _ = await present(alert, in: window)
    }

    /// Asks a yes/no question. Returns true when the confirm button is chosen.
    static func confirm(_ title: String, _ message: String, confirm: String,
                        style: NSAlert.Style = .warning, in window: NSWindow?) async -> Bool {
        let alert = makeAlert(title, message, style: style, buttons: [confirm, "Cancel"])
        return await present(alert, in: window) == .alertFirstButtonReturn
    }

    /// Asks for a line or paragraph of text. Returns nil when cancelled.
    static func text(_ title: String, _ message: String = "", initial: String = "", placeholder: String = "",
                     multiline: Bool = false, confirm: String = "OK", in window: NSWindow?) async -> String? {
        let alert = makeAlert(title, message, style: .informational, buttons: [confirm, "Cancel"])
        let field = NSTextField(string: initial)
        if multiline {
            field.usesSingleLineMode = false
            field.cell?.wraps = true
            field.cell?.isScrollable = false
        }
        field.placeholderString = placeholder
        field.frame = NSRect(x: 0, y: 0, width: 300, height: multiline ? 96 : 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard await present(alert, in: window) == .alertFirstButtonReturn else { return nil }
        return field.stringValue
    }

    /// Asks for a password; with `confirming`, a second field must match.
    static func password(_ title: String, _ message: String, confirming: Bool,
                         in window: NSWindow?) async -> String? {
        let alert = makeAlert(title, message, style: .informational, buttons: ["OK", "Cancel"])
        let first = secureField("Password")
        let second = secureField("Verify")
        let stack = NSStackView(views: confirming ? [first, second] : [first])
        stack.orientation = .vertical
        stack.frame = NSRect(x: 0, y: 0, width: 260, height: confirming ? 56 : 24)
        alert.accessoryView = stack
        alert.window.initialFirstResponder = first
        guard await present(alert, in: window) == .alertFirstButtonReturn else { return nil }
        guard !first.stringValue.isEmpty else {
            await inform("The password cannot be empty.", in: window)
            return nil
        }
        if confirming, first.stringValue != second.stringValue {
            await inform("The passwords do not match.", in: window)
            return nil
        }
        return first.stringValue
    }

    /// Presents an error using its localized description and recovery suggestion.
    static func show(_ error: Error, in window: NSWindow?) async {
        let alert = NSAlert(error: error)
        _ = await present(alert, in: window)
    }

    // MARK: Helpers

    private static func makeAlert(_ title: String, _ message: String, style: NSAlert.Style,
                                  buttons: [String]) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = style
        buttons.forEach { alert.addButton(withTitle: $0) }
        return alert
    }

    private static func secureField(_ placeholder: String) -> NSSecureTextField {
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.placeholderString = placeholder
        return field
    }

    private static func present(_ alert: NSAlert, in window: NSWindow?) async -> NSApplication.ModalResponse {
        guard let window, window.attachedSheet == nil else { return alert.runModal() }
        return await alert.beginSheetModal(for: window)
    }
}
