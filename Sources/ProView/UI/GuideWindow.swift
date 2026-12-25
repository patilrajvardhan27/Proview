import AppKit
import SwiftUI

/// The guide: a short tour shown once, the first time ProView starts with nothing to open,
/// and whenever it is chosen from the Help menu or the welcome window.
final class GuideWindowController: NSWindowController, NSWindowDelegate {
    static let shared = GuideWindowController()
    /// The welcome window's size, so one takes the other's place without a jump.
    private static let size = WelcomeWindowController.size

    private let progress = GuideProgress()
    /// Opened with no documents on screen: it steps aside for the first document, and
    /// otherwise hands over to the welcome window when it closes. Opened beside a document
    /// (from the Help menu) it stays, so the steps can be followed while reading them.
    private var isIntroduction = false

    private init() {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: Self.size),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: true)
        window.title = "ProView Guide"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        super.init(window: window)
        window.delegate = self
        window.contentView = DocumentDropView(content: GuideView(progress: progress, close: { [weak self] in self?.close() }))
        window.setContentSize(Self.size)
        NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey(_:)),
                                               name: NSWindow.didBecomeKeyNotification, object: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func showWindow(_ sender: Any?) {
        AppPreferences.hasSeenGuide = true
        if window?.isVisible != true {
            progress.step = .welcome
            isIntroduction = NSDocumentController.shared.documents.isEmpty
            window?.center()
        }
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
        NSApp.activate()
    }

    @objc private func windowBecameKey(_ notification: Notification) {
        guard isIntroduction, window?.isVisible == true, let key = notification.object as? NSWindow,
              key.windowController is DocumentWindowController else { return }
        isIntroduction = false
        close()
    }

    func windowWillClose(_ notification: Notification) {
        guard isIntroduction else { return }
        isIntroduction = false
        if AppPreferences.showsWelcome, NSDocumentController.shared.documents.isEmpty {
            WelcomeWindowController.shared.showWindow(nil)
        }
    }
}

// MARK: - Steps

enum GuideStep: Int, CaseIterable {
    case welcome, open, navigate, markup, ask, finish

    /// The name in the list of steps.
    var name: String {
        switch self {
        case .welcome: return "Welcome"
        case .open: return "Open a document"
        case .navigate: return "Find your way"
        case .markup: return "Mark it up"
        case .ask: return "Ask a question"
        case .finish: return "Try it"
        }
    }

    var title: String {
        switch self {
        case .welcome: return "Ask a question, see the exact lines"
        case .open: return "Open a PDF or Word file"
        case .navigate: return "Find your way around"
        case .markup: return "Mark up the page"
        case .ask: return "Set up question search"
        case .finish: return "Try it on a practice document"
        }
    }

    var text: String {
        switch self {
        case .welcome:
            return "ProView is a PDF reader that points to the answer in your document. "
                + "The lines that answer your question light up, so you read the source itself."
        case .open:
            return "Press ⌘O, or drop a file on this window. Word, OpenDocument and RTF files open as PDF copies, "
                + "and the original file is never changed."
        case .navigate:
            return "The sidebar holds thumbnails, the table of contents, annotations, bookmarks and search results. "
                + "ProView remembers the page you were on."
        case .markup:
            return "Pick a tool in the toolbar, then drag across text to highlight it. Notes and text boxes go where you click. "
                + "Markup is saved in the PDF, and ⌘Z undoes it."
        case .ask:
            return "This is optional and uses your own API key, kept in your Mac’s keychain. Once a key is saved, ProView sends "
                + "a document’s text to the platform you chose when the document opens and when you ask. "
                + "Settings can limit that to when you ask."
        case .finish:
            return "The practice document has something to highlight, a word to find and questions to ask. "
                + "This guide is always in the Help menu."
        }
    }

    var next: GuideStep? { GuideStep(rawValue: rawValue + 1) }
    var previous: GuideStep? { GuideStep(rawValue: rawValue - 1) }
}

// A StateObject/ObservedObject rather than @State: the Command Line Tools ship without
// SwiftUI's macro plugin.
final class GuideProgress: ObservableObject {
    @Published var step = GuideStep.welcome
}

// MARK: - Views

struct GuideView: View {
    @ObservedObject var progress: GuideProgress
    let close: () -> Void

    private var step: GuideStep { progress.step }

    var body: some View {
        HStack(spacing: 0) {
            steps
                .frame(width: 210)
                .frame(maxHeight: .infinity)
                .background(LinearGradient(colors: [Color.brandSoft, Color(nsColor: Theme.chrome)],
                                           startPoint: .top, endPoint: .bottom))
            VStack(alignment: .leading, spacing: 0) {
                illustration
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(nsColor: Theme.canvas)))
                    .accessibilityHidden(true)
                Text(step.title)
                    .font(.system(size: 22, weight: .semibold))
                    .padding(.top, 18)
                    .accessibilityAddTraits(.isHeader)
                Text(step.text)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                Spacer(minLength: 12)
                controls
            }
            .padding(EdgeInsets(top: 32, leading: 30, bottom: 20, trailing: 30))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .ignoresSafeArea()
        .tint(.brand)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Image(nsImage: AppDelegate.logo).resizable().interpolation(.high).frame(width: 34, height: 34)
                    .accessibilityHidden(true)
                Text("ProView").font(.system(size: 15, weight: .semibold))
            }
            .padding(.leading, 6)
            .padding(.bottom, 14)
            ForEach(GuideStep.allCases, id: \.self) { item in
                Button { progress.step = item } label: {
                    HStack(spacing: 9) {
                        Text("\(item.rawValue + 1)")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(item == step ? Color.white : Color.brand)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(item == step ? Color.brand : Color.white))
                        Text(item.name).font(.system(size: 13, weight: item == step ? .semibold : .regular))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .background(RoundedRectangle(cornerRadius: 8).fill(item == step ? Color.white.opacity(0.75) : .clear))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step \(item.rawValue + 1), \(item.name)")
                .accessibilityAddTraits(item == step ? .isSelected : [])
            }
            Spacer()
        }
        .padding(EdgeInsets(top: 48, leading: 12, bottom: 20, trailing: 12))
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if let previous = step.previous {
                Button("Back") { progress.step = previous }
            } else {
                Button("Skip", action: close)
            }
            Spacer()
            switch step {
            case .open:
                Button("Open…") { NSDocumentController.shared.openDocument(nil) }
            case .ask:
                Button("Add an API Key…") { SettingsWindowController.shared.showQuestionSearch(nil) }
            case .finish:
                Button("Done", action: close)
            default:
                EmptyView()
            }
            Button(step.next == nil ? "Open Practice Document" : "Continue", action: proceed)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
    }

    /// Looks up the step when pressed: SwiftUI keeps the Return shortcut's first action, so one
    /// that captured the step would go on repeating it.
    private func proceed() {
        if let next = progress.step.next { progress.step = next } else { PracticeDocument.open() }
    }

    @ViewBuilder private var illustration: some View {
        switch step {
        case .welcome: WelcomeIllustration()
        case .open: OpenIllustration()
        case .navigate: NavigateIllustration()
        case .markup: MarkupIllustration()
        case .ask: AskIllustration()
        case .finish: ShortcutIllustration()
        }
    }
}
