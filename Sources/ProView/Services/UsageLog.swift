import Foundation
import Observation
import ReaderCore

/// One question sent to an AI platform: the tokens it used and, where prices are known,
/// what it probably cost. No document text or question is kept here.
struct UsageEntry: Codable, Identifiable, Equatable {
    var id: UUID
    var date: Date
    /// `AIProvider.rawValue`.
    var provider: String
    var model: String
    var usage: TokenUsage
    /// US dollars, estimated from list prices; nil when the model's prices aren't known.
    var cost: Double?

    var platform: AIProvider? { AIProvider(rawValue: provider) }
}

/// Totals for a group of questions.
struct UsageTotals: Equatable {
    var questions = 0
    var usage = TokenUsage()
    var cost = 0.0
    /// Questions whose cost couldn't be estimated (their tokens still count).
    var unpriced = 0

    mutating func add(_ entry: UsageEntry) {
        questions += 1
        usage = usage + entry.usage
        if let price = entry.cost { cost += price } else { unpriced += 1 }
    }
}

/// The time span the usage screen summarises.
enum UsagePeriod: String, CaseIterable, Identifiable {
    case today = "Today", week = "7 Days", month = "This Month", all = "All Time"
    var id: Self { self }

    func contains(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch self {
        case .today: return calendar.isDate(date, inSameDayAs: now)
        case .week:
            let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
            return date >= start
        case .month: return calendar.isDate(date, equalTo: now, toGranularity: .month)
        case .all: return true
        }
    }
}

/// API usage of question search, kept on this Mac only (Application Support).
@Observable
final class UsageLog {
    static let shared = UsageLog()

    private(set) var entries: [UsageEntry] = []
    private static let limit = 20_000

    private init() {
        reload()
    }

    private var fileURL: URL {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ProView", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent("api-usage.json")
    }

    func record(_ usage: TokenUsage, provider: AIProvider, model: String, date: Date = Date()) {
        let cost = UsagePricing.cost(of: usage, model: model, provider: provider)
        entries.insert(UsageEntry(id: UUID(), date: date, provider: provider.rawValue, model: model,
                                  usage: usage, cost: cost), at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
        persist()
    }

    func clear() {
        entries = []
        persist()
    }

    func totals(in period: UsagePeriod) -> UsageTotals {
        entries.filter { period.contains($0.date) }.reduce(into: UsageTotals()) { $0.add($1) }
    }

    /// Totals per platform and model, most expensive (then most used) first.
    func breakdown(in period: UsagePeriod) -> [(provider: String, model: String, totals: UsageTotals)] {
        var groups: [String: (String, String, UsageTotals)] = [:]
        for entry in entries where period.contains(entry.date) {
            let key = entry.provider + "\u{0}" + entry.model
            var group = groups[key] ?? (entry.provider, entry.model, UsageTotals())
            group.2.add(entry)
            groups[key] = group
        }
        return groups.values.map { (provider: $0.0, model: $0.1, totals: $0.2) }
            .sorted { ($0.totals.cost, $0.totals.usage.total) > ($1.totals.cost, $1.totals.usage.total) }
    }

    // MARK: Storage

    func reload() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = (try? Data(contentsOf: fileURL)).flatMap { try? decoder.decode([UsageEntry].self, from: $0) } ?? []
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(entries) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
