import AppKit
import PDFKit

/// Layout, appearance, sidebar and slideshow commands.
extension DocumentWindowController {
    @objc func setDisplayLayout(_ sender: NSMenuItem) {
        guard let layout = DisplayLayout(rawValue: sender.tag) else { return }
        session.setLayout(layout)
    }

    @objc func toggleDisplayOption(_ sender: NSMenuItem) {
        guard let option = DisplayOption(rawValue: sender.tag) else { return }
        session.toggle(option)
    }

    @objc func setReadingAppearance(_ sender: NSMenuItem) {
        guard let appearance = ReadingAppearance(rawValue: sender.tag) else { return }
        session.chooseAppearance(appearance)
    }

    @objc func showSidebarPane(_ sender: NSMenuItem) {
        guard let pane = SidebarPane(rawValue: sender.tag) else { return }
        split.isSidebarCollapsed = false
        split.sidebar.show(pane)
    }

    // MARK: Slideshow

    @objc func toggleSlideshow(_ sender: Any?) {
        if slideshow != nil {
            endSlideshow()
            if window?.styleMask.contains(.fullScreen) == true { window?.toggleFullScreen(sender) }
        } else {
            startSlideshow()
        }
    }

    func startSlideshow() {
        guard slideshow == nil, session.pageCount > 0, let window else { return }
        slideshow = SlideshowState(layout: DisplayLayout(mode: pdfView.displayMode),
                                   autoScales: pdfView.autoScales,
                                   scaleFactor: pdfView.scaleFactor,
                                   sidebarCollapsed: split.isSidebarCollapsed,
                                   background: pdfView.backgroundColor)
        split.isSidebarCollapsed = true
        split.viewer.showsCard = false
        pdfView.displayMode = .singlePage
        pdfView.autoScales = true
        pdfView.backgroundColor = .black
        window.makeFirstResponder(pdfView)
        if !window.styleMask.contains(.fullScreen) { window.toggleFullScreen(nil) }
    }

    func endSlideshow() {
        guard let state = slideshow else { return }
        slideshow = nil
        pdfView.displayMode = state.layout.mode
        pdfView.backgroundColor = state.background
        pdfView.autoScales = state.autoScales
        if !state.autoScales { pdfView.scaleFactor = state.scaleFactor }
        split.isSidebarCollapsed = state.sidebarCollapsed
        split.viewer.showsCard = true
    }
}
