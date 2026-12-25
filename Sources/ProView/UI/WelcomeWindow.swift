import AppKit
import SwiftUI

/// The window shown at launch when nothing else opens: the logo, an Open… button, ways to
/// get started and recent documents. Files can be dropped anywhere on it. It closes itself
/// as soon as a document window appears.
final class WelcomeWindowController: NSWindowController {
    static let shared = WelcomeWindowController()
    /// Small enough for a 13-inch MacBook at its largest text size.
    static let size = NSSize(width: 760, height: 470)

    private init() {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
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
        window?.contentView = DocumentDropView(content: WelcomeView(recents: Self.recentDocuments()))
        window?.setContentSize(Self.size)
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
            VStack(spacing: 0) {
                getStarted
                recentList
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            Text("or drop a PDF, Word, OpenDocument\nor RTF file on this window")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            Toggle("Show this window at launch", isOn: $launch.showsWelcome)
                .toggleStyle(.checkbox)
                .font(.caption)
                .padding(.bottom, 18)
        }
        .padding(.horizontal, 20)
    }

    private var getStarted: some View {
        let provider = AppPreferences.questionProvider
        let hasKey = KeychainStore.hasKey(for: provider)
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeading("Get started").padding(.horizontal, 20)
            HStack(spacing: 10) {
                StartCard(symbol: "book", title: "Guide", detail: "The basics in six steps") {
                    GuideWindowController.shared.showWindow(nil)
                }
                StartCard(symbol: "highlighter", title: "Practice", detail: "A document to try things on") {
                    PracticeDocument.open()
                }
                StartCard(symbol: hasKey ? "checkmark.circle" : "sparkles", title: "Question search",
                          detail: hasKey ? "Ready with \(provider.title)" : "Add an API key to ask") {
                    SettingsWindowController.shared.showQuestionSearch(nil)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 20)
        }
        .padding(.top, 36)
    }

    private var recentList: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeading("Recent documents")
                .padding(.horizontal, 20)
                .padding(.top, 24)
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

private struct SectionHeading: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }
}

/// One of the three ways to get started, side by side above the recent documents.
private struct StartCard: View {
    let symbol: String
    let title: String
    let detail: String
    let action: () -> Void
    @StateObject private var hover = HoverState()

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(Color.brand)
                    .frame(height: 24)
                    .padding(.bottom, 3)
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary)
                    .lineLimit(2, reservesSpace: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hover.isHovering ? Color(nsColor: Theme.chrome) : Color.brandSoft))
        }
        .buttonStyle(.plain)
        .onHover { hover.isHovering = $0 }
        .accessibilityLabel("\(title). \(detail)")
    }
}

private struct RecentRow: View {
    let url: URL
    @StateObject private var hover = HoverState()

    var body: some View {
        Button {
            NSDocumentController.shared.open(url)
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
