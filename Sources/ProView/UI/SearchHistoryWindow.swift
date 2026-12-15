import AppKit
import SwiftUI

/// Shows the search history (opened from Settings ▸ General), to filter, delete or clear it.
final class SearchHistoryWindowController: NSWindowController {
    static let shared = SearchHistoryWindowController()

    private init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 560),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: true)
        window.title = "Search History"
        window.contentMinSize = NSSize(width: 420, height: 360)
        window.contentView = NSHostingView(rootView: SearchHistoryView(history: .shared))
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("SearchHistory")
        super.init(window: window)
    }

    required init?(coder: NSCoder) { nil }

    func show() {
        SearchHistory.shared.reload()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

private struct SearchHistoryView: View {
    let history: SearchHistory
    // A StateObject rather than @State: the Command Line Tools ship without SwiftUI's macro plugin.
    @StateObject private var filter = FilterText()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(nsImage: AppDelegate.logo)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 40, height: 40)
                    .accessibilityLabel("ProView logo")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Search History").font(.system(size: 15, weight: .semibold))
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Filter history", text: $filter.text).textFieldStyle(.plain)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.brandSoft))
                Button("Clear All", role: .destructive) { history.clear() }
                    .disabled(history.entries.isEmpty)
            }
            .padding(14)
            Divider()
            let entries = filtered
            if entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock").font(.system(size: 26, weight: .light)).foregroundStyle(.secondary)
                    Text(history.entries.isEmpty ? "No searches yet" : "No matches").font(.headline)
                    Text(history.entries.isEmpty ? "Words you find and questions you ask appear here."
                                                 : "Try a different word.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(grouped(entries), id: \.0) { day, items in
                        Section(day) {
                            ForEach(items) { entry in row(entry) }
                        }
                    }
                }
            }
        }
        .tint(.brand)
    }

    private func row(_ entry: SearchEntry) -> some View {
        HStack(spacing: 10) {
            Image(systemName: entry.kind.symbol).foregroundStyle(Color.brand).frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.query).lineLimit(2)
                Text("\(entry.kind.title) · \(entry.context) · \(entry.date.formatted(date: .omitted, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button { history.remove(entry) } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(.tertiary)
                .help("Remove from history")
                .accessibilityLabel("Remove \(entry.query) from history")
        }
        .padding(.vertical, 2)
    }

    private var summary: String {
        let count = history.entries.count
        let searches = count == 1 ? "1 search" : "\(count) searches"
        return count == 0 ? "Kept on this Mac only" : "\(searches), kept on this Mac only"
    }

    private var filtered: [SearchEntry] {
        let text = filter.text.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return history.entries }
        return history.entries.filter {
            $0.query.localizedCaseInsensitiveContains(text) || $0.context.localizedCaseInsensitiveContains(text)
        }
    }

    private func grouped(_ entries: [SearchEntry]) -> [(String, [SearchEntry])] {
        let calendar = Calendar.current
        var groups: [(String, [SearchEntry])] = []
        for entry in entries {
            let day = calendar.isDateInToday(entry.date) ? "Today"
                : calendar.isDateInYesterday(entry.date) ? "Yesterday"
                : entry.date.formatted(date: .complete, time: .omitted)
            if groups.last?.0 == day { groups[groups.count - 1].1.append(entry) } else { groups.append((day, [entry])) }
        }
        return groups
    }
}

private final class FilterText: ObservableObject {
    @Published var text = ""
}
