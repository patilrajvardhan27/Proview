import AppKit
import ReaderCore
import SwiftUI

/// Settings ▸ Usage: how much question search has used each AI platform, and roughly what it cost.
/// Opened from its Settings tab, Window ▸ API Usage & Cost, and Settings ▸ Question Search.
final class UsageSettingsPane: SettingsPane {
    static let height: CGFloat = 470

    override var symbol: NSImage? { .symbol("chart.bar.xaxis", "Usage") }

    override init(nibName: NSNib.Name?, bundle: Bundle?) {
        super.init(nibName: nil, bundle: nil)
        title = "Usage"
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let host = NSHostingView(rootView: UsageView(log: .shared))
        host.frame = NSRect(x: 0, y: 0, width: Self.width, height: Self.height)
        view = host
    }

    override var fittingSize: NSSize { NSSize(width: Self.width, height: Self.height) }

    override func refresh() { UsageLog.shared.reload() }
}

private final class PeriodChoice: ObservableObject {
    @Published var period = UsagePeriod.month
    @Published var confirmsClear = false
}

private struct UsageView: View {
    let log: UsageLog
    // A StateObject rather than @State: the Command Line Tools ship without SwiftUI's macro plugin.
    @StateObject private var choice = PeriodChoice()

    var body: some View {
        let totals = log.totals(in: choice.period)
        let rows = log.breakdown(in: choice.period)
        VStack(alignment: .leading, spacing: 14) {
            header
            Picker("Period", selection: $choice.period) {
                ForEach(UsagePeriod.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            HStack(spacing: 10) {
                tile("Questions", totals.questions.formatted(), detail: nil)
                tile("Tokens", Self.tokens(totals.usage.total),
                     detail: "\(Self.tokens(totals.usage.prompt)) in · \(Self.tokens(totals.usage.output)) out")
                tile("Estimated cost", Self.money(totals.cost, unpriced: totals.unpriced, of: totals.questions),
                     detail: costDetail(totals))
            }

            if rows.isEmpty {
                empty
            } else {
                table(rows)
            }

            footer
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .tint(.brand)
    }

    // MARK: Parts

    private var header: some View {
        Text("Question search on this Mac, counted from the tokens each platform reports.")
            .font(.caption).foregroundStyle(.secondary)
    }

    /// A headline figure: label above, number in the primary text colour.
    private func tile(_ label: String, _ value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 22, weight: .semibold).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(detail ?? " ").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
        .accessibilityElement(children: .combine)
    }

    private func table(_ rows: [(provider: String, model: String, totals: UsageTotals)]) -> some View {
        let columns = [GridItem(.flexible(minimum: 130), alignment: .leading)]
            + Array(repeating: GridItem(.fixed(62), alignment: .trailing), count: 5)
        // The box hugs its rows; the scroll view only matters once many models have been used.
        return ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                ForEach(["Model", "Questions", "Input", "Output", "Cached", "Cost"], id: \.self) { title in
                    Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(rows.indices, id: \.self) { index in
                    let row = rows[index]
                    let platform = AIProvider(rawValue: row.provider)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Self.modelName(row.model, platform)).lineLimit(1)
                        Text(platform.map { "\($0.title) · \($0.company)" } ?? row.provider)
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(row.totals.questions.formatted())
                    Text(Self.tokens(row.totals.usage.input + row.totals.usage.cacheWrite))
                    Text(Self.tokens(row.totals.usage.output))
                    Text(Self.tokens(row.totals.usage.cacheRead))
                    Text(row.totals.unpriced == row.totals.questions ? "—"
                         : Self.money(row.totals.cost, unpriced: row.totals.unpriced, of: row.totals.questions))
                        .help(row.totals.unpriced > 0 ? "ProView doesn’t know this model’s prices; "
                              + "see the platform’s console for charges." : "Estimated at list prices")
                }
            }
            .font(.system(size: 12).monospacedDigit())
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.bar").font(.system(size: 26, weight: .light)).foregroundStyle(.secondary)
            Text(log.entries.isEmpty ? "No questions asked yet" : "No questions in this period").font(.headline)
            Text("Press ⌥⌘F in a document and ask a question; its usage appears here.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footer: some View {
        let provider = AppPreferences.questionProvider
        return HStack(alignment: .top, spacing: 12) {
            Text("Costs are estimates at list prices, for Claude models. Other platforms show tokens only. "
                 + "Your exact charges are in each platform’s own console.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Open \(provider.company) Console") {
                if let url = URL(string: "https://" + provider.keyPage) { NSWorkspace.shared.open(url) }
            }
            Button("Clear…", role: .destructive) { choice.confirmsClear = true }
                .disabled(log.entries.isEmpty)
                .confirmationDialog("Clear all usage records?", isPresented: $choice.confirmsClear) {
                    Button("Clear", role: .destructive) { log.clear() }
                } message: {
                    Text("This only clears ProView’s records on this Mac. It doesn’t change your bill.")
                }
        }
    }

    private func costDetail(_ totals: UsageTotals) -> String? {
        guard totals.unpriced > 0 else { return totals.questions > 0 ? "At list prices" : nil }
        return totals.unpriced == totals.questions ? "Prices unknown for these models"
            : "\(totals.unpriced) question\(totals.unpriced == 1 ? "" : "s") not priced"
    }

    // MARK: Formatting

    static func tokens(_ count: Int) -> String {
        count.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }

    /// Dollars, with more decimals for the small amounts single questions cost.
    static func money(_ amount: Double, unpriced: Int, of questions: Int) -> String {
        if questions > 0, unpriced == questions { return "—" }
        let digits = amount > 0 && amount < 0.01 ? 4 : 2
        let text = amount.formatted(.currency(code: "USD").precision(.fractionLength(digits)))
        return unpriced > 0 ? text + "+" : text
    }

    static func modelName(_ id: String, _ platform: AIProvider?) -> String {
        platform?.models.first { $0.id == id }?.name ?? id
    }
}
