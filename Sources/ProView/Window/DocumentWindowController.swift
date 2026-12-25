import AppKit
import PDFKit

/// Saved view configuration restored when a slideshow ends.
struct SlideshowState {
    let layout: DisplayLayout
    let autoScales: Bool
    let scaleFactor: CGFloat
    let sidebarCollapsed: Bool
    let background: NSColor
}

/// Owns one document window. Menu and toolbar commands are implemented in extensions.
final class DocumentWindowController: NSWindowController, NSWindowDelegate {
    let session = ReaderSession()
    let split: ReaderSplitViewController
    private(set) var toolbarController: WindowToolbar?
    var slideshow: SlideshowState?

    init() {
        split = ReaderSplitViewController(session: session)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.minSize = NSSize(width: 560, height: 400)
        window.tabbingMode = .automatic
        window.toolbarStyle = .unified
        // Blue-and-white theme: the toolbar sits on the same soft background as the
        // sidebar and page cards, with no hard line beneath it.
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.backgroundColor = Theme.chrome
        super.init(window: window)

        window.contentViewController = split
        window.delegate = self
        let toolbar = WindowToolbar(session: session, controller: self)
        toolbarController = toolbar
        window.toolbar = toolbar.toolbar
        toolbar.addLogoIfNeeded()
        shouldCascadeWindows = true
        // Opening, unlocking or reverting a document sends it to the AI, when that's on.
        session.observe { [weak self] event in
            if case .documentLoaded = event { self?.sendDocumentOnOpen() }
        }
        if !window.setFrameUsingName(Self.frameName) {
            // Setting contentViewController shrank the window to its content's smallest fit, so
            // ask for the size again: room for a whole page, within what the screen can show.
            let available = (NSScreen.main ?? window.screen)?.visibleFrame.size ?? Self.defaultSize
            window.setFrame(NSRect(x: 0, y: 0, width: min(Self.defaultSize.width, available.width),
                                   height: min(Self.defaultSize.height, available.height)), display: false)
            window.center()
        }
        window.setFrameAutosaveName(Self.frameName)
    }

    required init?(coder: NSCoder) { nil }

    private static let frameName = "ReaderDocumentWindow"
    /// A new window's size, until the person resizes one.
    private static let defaultSize = NSSize(width: 1100, height: 780)

    override var document: AnyObject? {
        didSet {
            guard let current = document as? ReaderDocument, current !== oldValue else { return }
            session.attach(current)
            window?.subtitle = current.windowSubtitle
        }
    }

    var readerDocument: ReaderDocument? { document as? ReaderDocument }

    /// The window to attach sheets to.
    var sheetWindow: NSWindow? { window }

    /// Runs async work and presents any error as a sheet on this window.
    func run(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
            } catch is CancellationError {
                return
            } catch {
                await Prompts.show(error, in: self.window)
            }
        }
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        session.saveState()
        session.search.cancel()
        SpeechReader.shared.stop()
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        endSlideshow()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        toolbarController?.refresh()
    }
}
