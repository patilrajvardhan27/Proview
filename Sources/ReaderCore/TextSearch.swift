import Foundation

/// Locates matches in plain text and produces readable context snippets.
public enum TextSearch {
    public static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
    /// Hard cap so a one-letter query on a huge document cannot exhaust memory.
    public static let maximumMatches = 5000

    /// Returns UTF-16 ranges (compatible with PDFKit character indices) of every match.
    public static func ranges(of query: String, in text: String, limit: Int = maximumMatches) -> [NSRange] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, limit > 0 else { return [] }
        let haystack = text as NSString
        var results: [NSRange] = []
        var searchRange = NSRange(location: 0, length: haystack.length)
        while results.count < limit, searchRange.length > 0 {
            let found = haystack.range(of: needle, options: options, range: searchRange)
            guard found.location != NSNotFound, found.length > 0 else { break }
            results.append(found)
            let next = found.location + found.length
            searchRange = NSRange(location: next, length: haystack.length - next)
        }
        return results
    }

    /// A single-line excerpt around `range`, with ellipses where text was cut.
    public static func context(for range: NSRange, in text: String, radius: Int = 40) -> String {
        let source = text as NSString
        let start = max(0, range.location - radius)
        let end = min(source.length, range.location + range.length + radius)
        guard start < end else { return "" }
        let excerpt = source.substring(with: NSRange(location: start, length: end - start))
            .components(separatedBy: .newlines)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return (start > 0 ? "…" : "") + excerpt + (end < source.length ? "…" : "")
    }
}
