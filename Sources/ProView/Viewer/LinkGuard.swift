import AppKit
import ReaderCore

/// Applies `LinkPolicy` to links activated inside a document.
enum LinkGuard {
    static func open(_ url: URL, from window: NSWindow?) {
        Task {
            switch LinkPolicy.evaluate(url) {
            case .block(let reason):
                await Prompts.inform("Link Blocked", reason, style: .warning, in: window)
            case .confirm(let destination):
                var message = destination.absoluteString
                if LinkPolicy.hasLookalikeRisk(destination) {
                    message += "\n\nWarning: the address uses characters that can imitate a different website."
                }
                let approved = await Prompts.confirm("Open this link in your browser?", message,
                                                     confirm: "Open Link", in: window)
                if approved { NSWorkspace.shared.open(destination) }
            }
        }
    }

    static func blockRemoteDocument(in window: NSWindow?) {
        Task {
            await Prompts.inform("Link Blocked",
                                 "This link tries to open another file. Open that file yourself if you trust it.",
                                 style: .warning, in: window)
        }
    }
}
