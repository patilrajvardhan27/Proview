import AppKit

/// Application lifecycle. Document handling is delegated to NSDocumentController.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// AppKit asks this only when launched or reopened with nothing to show.
    /// PDFs cannot be created empty, so show the guide the first time, and after that the
    /// welcome window (or, if it's turned off, the Open panel).
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        DispatchQueue.main.async {
            if !AppPreferences.hasSeenGuide {
                GuideWindowController.shared.showWindow(nil)
            } else if AppPreferences.showsWelcome {
                WelcomeWindowController.shared.showWindow(nil)
            } else {
                NSDocumentController.shared.openDocument(nil)
            }
        }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func applicationDidFinishLaunching(_ notification: Notification) {
        SearchMode.forgetStoredMode()
    }

    func applicationWillTerminate(_ notification: Notification) {
        SpeechReader.shared.stop()
    }
}

extension AppDelegate {
    @objc func showWelcome(_ sender: Any?) {
        WelcomeWindowController.shared.showWindow(sender)
    }

    @objc func showGuide(_ sender: Any?) {
        GuideWindowController.shared.showWindow(sender)
    }

    @objc func openPracticeDocument(_ sender: Any?) {
        PracticeDocument.open()
    }

    @objc func showQuestionSearchSettings(_ sender: Any?) {
        SettingsWindowController.shared.showQuestionSearch(sender)
    }

    @objc func showUsage(_ sender: Any?) {
        SettingsWindowController.shared.showUsage(sender)
    }

    @objc func showSettings(_ sender: Any?) {
        SettingsWindowController.shared.showWindow(sender)
    }

    /// The logo, straight from the app's resources: macOS's icon cache can still hold an
    /// older icon, and runs outside the app bundle have none.
    static var logo: NSImage {
        Bundle.main.url(forResource: "AppIcon", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
            ?? NSApp.applicationIconImage
    }

    /// About ProView, with the logo and a one-line description under the version.
    @objc func showAbout(_ sender: Any?) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let credits = NSAttributedString(
            string: "Read, mark up and search PDFs and Word documents, and ask questions about them with the AI platform you choose.",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                         .foregroundColor: NSColor.secondaryLabelColor,
                         .paragraphStyle: paragraph])
        NSApp.orderFrontStandardAboutPanel(options: [.applicationIcon: Self.logo, .credits: credits])
        NSApp.activate()
    }

}
