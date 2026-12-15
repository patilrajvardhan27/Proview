import AppKit
import SwiftUI

/// The window shown at launch when nothing else opens: the logo, an Open… button and
/// recent documents. It closes itself as soon as a document window appears.
final class WelcomeWindowController: NSWindowController {
    static let shared = WelcomeWindowController()

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 680, height: 420),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        window.title = "Welcome to ProView"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        super.init(window: window)
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey(_:)),
                                               name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func showWindow(_ sender: Any?) {
        // Rebuilt each time so the recent documents are current.
        window?.contentView = NSHostingView(rootView: WelcomeView(recents: Self.recentDocuments()))
        window?.setContentSize(NSSize(width: 680, height: 420))
        if window?.isVisible != true { window?.center() }
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
        NSApp.activate()
    }

    /// A document opened (from here, the Open panel, Finder or Open Recent): step aside.
    @objc private func windowBecameKey(_ notification: Notification) {
        guard let key = notification.object as? NSWindow, key.windowController is DocumentWindowController else { return }
        close()
    }

    private static func recentDocuments() -> [URL] {
        Array(NSDocumentController.shared.recentDocumentURLs.prefix(8))
    }
}

private struct WelcomeView: View {
    let recents: [URL]
    // A StateObject rather than @State: the Command Line Tools ship without SwiftUI's macro plugin.
    @StateObject private var launch = LaunchSetting()

    var body: some View {
        HStack(spacing: 0) {
            brand
                .frame(width: 280)
                .frame(maxHeight: .infinity)
                .background(LinearGradient(colors: [Color.brandSoft, Color(nsColor: Theme.chrome)],
                                           startPoint: .top, endPoint: .bottom))
            Divider()
            recentList
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white)
        }
        .frame(minWidth: 680, maxWidth: .infinity, minHeight: 420, maxHeight: .infinity)
        .ignoresSafeArea()
        .tint(.brand)
    }

    private var brand: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(nsImage: AppDelegate.logo)
                .resizable()
                .interpolation(.high)
                .frame(width: 112, height: 112)
                .accessibilityLabel("ProView logo")
            Text("ProView").font(.system(size: 26, weight: .semibold))
            Text(Self.version).font(.callout).foregroundStyle(.secondary)
            Spacer().frame(height: 14)
            Button {
                NSDocumentController.shared.openDocument(nil)
            } label: {
                Label("Open…", systemImage: "folder").frame(width: 150)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut("o", modifiers: .command)
            Text("PDF, Word, OpenDocument or RTF").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Toggle("Show this window at launch", isOn: $launch.showsWelcome)
                .toggleStyle(.checkbox)
                .font(.caption)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 20)
    }

    private var recentList: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("RECENT DOCUMENTS")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.top, 40)
                .padding(.bottom, 8)
            if recents.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.text").font(.system(size: 30, weight: .light)).foregroundStyle(.secondary)
                    Text("No recent documents").font(.headline)
                    Text("Documents you open appear here.").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(recents, id: \.self) { url in RecentRow(url: url) }
                    }
                    .padding(.horizontal, 10)
                }
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        guard let short = info?["CFBundleShortVersionString"] as? String else { return "PDF reader and annotator" }
        return "Version \(short)"
    }
}

private struct RecentRow: View {
    let url: URL
    @StateObject private var hover = HoverState()

    var body: some View {
        Button {
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
                if let error { NSApp.presentError(error) }
            }
        } label: {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(url.deletingPathExtension().lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Text(folder).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 8).fill(hover.isHovering ? Color.brandSoft : Color.clear))
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .help(url.path)
        .accessibilityLabel("Open \(url.lastPathComponent)")
    }

    /// "~/Documents/Reports" rather than the full path.
    private var folder: String {
        (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }
}

private final class HoverState: ObservableObject {
    @Published var isHovering = false
}

private final class LaunchSetting: ObservableObject {
    @Published var showsWelcome = AppPreferences.showsWelcome {
        didSet { AppPreferences.showsWelcome = showsWelcome }
    }
}
