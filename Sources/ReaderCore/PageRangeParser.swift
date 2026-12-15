import Foundation

/// Parses human page ranges such as "1-3, 5, 9-" into zero-based page indices.
public enum PageRangeParser {
    public enum ParseError: Error, Equatable, LocalizedError {
        case empty
        case invalidToken(String)
        case outOfBounds(Int)

        public var errorDescription: String? {
            switch self {
            case .empty: return "Enter at least one page or range."
            case .invalidToken(let token): return "“\(token)” is not a valid page or range."
            case .outOfBounds(let page): return "Page \(page) does not exist in this document."
            }
        }
    }

    /// Returns sorted, de-duplicated zero-based indices.
    /// - Parameter pageCount: number of pages in the document (must be > 0).
    public static func parse(_ input: String, pageCount: Int) throws -> [Int] {
        let tokens = input
            .split(whereSeparator: { $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty, pageCount > 0 else { throw ParseError.empty }

        var result = Set<Int>()
        for token in tokens {
            let range = try parseToken(token, pageCount: pageCount)
            result.formUnion(range.map { $0 - 1 })
        }
        return result.sorted()
    }

    private static func parseToken(_ token: String, pageCount: Int) throws -> ClosedRange<Int> {
        let parts = token.split(separator: "-", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        switch parts.count {
        case 1:
            let page = try number(parts[0], token: token, pageCount: pageCount)
            return page...page
        case 2:
            let lower = parts[0].isEmpty ? 1 : try number(parts[0], token: token, pageCount: pageCount)
            let upper = parts[1].isEmpty ? pageCount : try number(parts[1], token: token, pageCount: pageCount)
            guard lower <= upper else { throw ParseError.invalidToken(token) }
            return lower...upper
        default:
            throw ParseError.invalidToken(token)
        }
    }

    private static func number(_ text: String, token: String, pageCount: Int) throws -> Int {
        guard !text.isEmpty, text.allSatisfy(\.isASCII), let value = Int(text) else {
            throw ParseError.invalidToken(token)
        }
        guard (1...pageCount).contains(value) else { throw ParseError.outOfBounds(value) }
        return value
    }
}
