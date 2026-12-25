import AppKit
import SwiftUI

// The pictures in the guide, drawn from shapes so they stay sharp and match the theme.

private let markerYellow = Color(nsColor: AnnotationColor.yellow.color).opacity(0.55)

/// A page of grey "text", with some lines highlighted and an optional answer at its foot.
private struct MiniPage: View {
    var lines = 8
    var highlighted: Set<Int> = []
    var underlined: Set<Int> = []
    var answer: String?
    private static let widths: [CGFloat] = [0.94, 1, 0.88, 0.97, 0.62, 0.96, 0.9, 0.5]

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width - 28
            VStack(alignment: .leading, spacing: 5) {
                ForEach(0..<lines, id: \.self) { index in
                    Capsule()
                        .fill(Color.black.opacity(highlighted.contains(index) ? 0.5 : 0.16))
                        .frame(width: width * Self.widths[index % Self.widths.count], height: 4)
                        .padding(.vertical, 3)
                        .padding(.horizontal, 3)
                        .background(highlighted.contains(index) ? markerYellow : .clear)
                        .overlay(alignment: .bottom) {
                            if underlined.contains(index) { Color.brand.frame(height: 1.5) }
                        }
                }
                if let answer {
                    Spacer(minLength: 0)
                    Text(answer).font(.system(size: 9, design: .serif)).foregroundStyle(.black)
                }
            }
            .padding(EdgeInsets(top: 14, leading: 11, bottom: 11, trailing: 11))
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(RoundedRectangle(cornerRadius: 5).fill(.white))
        .shadow(color: Color.brand.opacity(0.16), radius: 9, y: 3)
    }
}

/// A key or key combination, drawn as a keycap.
struct KeyCap: View {
    let keys: String

    var body: some View {
        Text(keys)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 7)
            .frame(minWidth: 26, minHeight: 22)
            .background(RoundedRectangle(cornerRadius: 5).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.black.opacity(0.14)))
    }
}

struct WelcomeIllustration: View {
    var body: some View {
        HStack(spacing: 22) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.brand)
                Text("When does the lease end?").font(.system(size: 12))
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(Capsule().fill(.white))
            .overlay(Capsule().strokeBorder(Color.brand.opacity(0.35)))
            Image(systemName: "arrow.right").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.brand)
            MiniPage(lines: 7, highlighted: [3, 4], answer: "* The lease ends on 31 March.")
                .frame(width: 170, height: 172)
        }
    }
}

struct OpenIllustration: View {
    private let kinds = [("PDF", "doc.richtext"), ("Word", "doc.text"), ("ODT", "doc.plaintext"), ("RTF", "doc.plaintext")]

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 26) {
                ForEach(kinds, id: \.0) { name, symbol in
                    VStack(spacing: 7) {
                        Image(systemName: symbol).font(.system(size: 34, weight: .light)).foregroundStyle(Color.brand)
                        Text(name).font(.system(size: 12, weight: .medium))
                    }
                    .frame(width: 58)
                }
            }
            HStack(spacing: 7) {
                Text("Drop a file here or press").foregroundStyle(.secondary)
                KeyCap(keys: "⌘O")
            }
            .font(.system(size: 12))
        }
        .frame(width: 420, height: 156)
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(Color.brand.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
    }
}

struct NavigateIllustration: View {
    var body: some View {
        HStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 11) {
                ForEach(SidebarPane.allCases, id: \.self) { pane in
                    HStack(spacing: 9) {
                        Image(nsImage: pane.image).renderingMode(.template).foregroundStyle(Color.brand).frame(width: 18)
                        Text(pane.title).font(.system(size: 12))
                        Spacer(minLength: 10)
                        KeyCap(keys: "⌥⌘\(pane.rawValue + 1)")
                    }
                }
            }
            .frame(width: 235)
            MiniPage(lines: 8).frame(width: 140, height: 172)
        }
    }
}

struct MarkupIllustration: View {
    private let tools: [(AnnotationTool, String)] = [(.highlight, "⌃⌘H"), (.underline, "⌃⌘U"), (.note, "⌃⌘N"),
                                                     (.text, "⌃⌘T"), (.ink, "⌃⌘P")]

    var body: some View {
        HStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 11) {
                ForEach(tools, id: \.0) { tool, keys in
                    HStack(spacing: 9) {
                        Image(nsImage: tool.image).renderingMode(.template).foregroundStyle(Color.brand).frame(width: 18)
                        Text(tool.title).font(.system(size: 12))
                        Spacer(minLength: 10)
                        KeyCap(keys: keys)
                    }
                }
            }
            .frame(width: 200)
            MiniPage(lines: 8, highlighted: [1, 2], underlined: [5]).frame(width: 140, height: 172)
        }
    }
}

struct AskIllustration: View {
    private let steps = [("key", "Get a key", "from Claude, ChatGPT, Gemini or another platform"),
                         ("gearshape", "Paste it", "in Settings ▸ Question Search"),
                         ("text.magnifyingglass", "Ask", "press ⌥⌘F, type a question, then Return")]

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(steps, id: \.1) { symbol, title, detail in
                VStack(spacing: 8) {
                    Image(systemName: symbol).font(.system(size: 24, weight: .regular)).foregroundStyle(Color.brand)
                        .frame(height: 30)
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.top, 18)
                .frame(width: 146, height: 146, alignment: .top)
                .background(RoundedRectangle(cornerRadius: 10).fill(.white))
                .shadow(color: Color.brand.opacity(0.1), radius: 7, y: 2)
            }
        }
    }
}

struct ShortcutIllustration: View {
    private let columns = [[("⌘O", "Open"), ("⌘F", "Find words"), ("⌥⌘F", "Ask a question"), ("⌃⌘H", "Highlight")],
                           [("⌥⌘S", "Show or hide sidebar"), ("⌥⌘G", "Go to page"), ("⌘D", "Bookmark the page"), ("⌘9", "Zoom to fit")]]

    var body: some View {
        HStack(alignment: .top, spacing: 36) {
            ForEach(columns, id: \.first!.0) { column in
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(column, id: \.0) { keys, name in
                        HStack(spacing: 10) {
                            KeyCap(keys: keys).frame(width: 52, alignment: .trailing)
                            Text(name).font(.system(size: 12))
                        }
                    }
                }
            }
        }
    }
}
