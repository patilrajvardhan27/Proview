import Foundation

/// A numbered stretch of a page's text: the unit question search can highlight.
public struct Passage: Sendable, Equatable {
    public let id: Int
    public let pageIndex: Int
    /// UTF-16 range in the page's text (compatible with PDFKit character indices).
    public let range: NSRange
    public let text: String

    public init(id: Int, pageIndex: Int, range: NSRange, text: String) {
        self.id = id
        self.pageIndex = pageIndex
        self.range = range
        self.text = text
    }
}

/// Splits page text into paragraph-sized passages along line boundaries.
public enum PassageSegmenter {
    /// Passages close at a sentence end once they reach this many characters…
    public static let targetLength = 120
    /// …and unconditionally at this length.
    public static let maximumLength = 300

    public static func passages(pageIndex: Int, text: String, startingID: Int) -> [Passage] {
        let source = text as NSString
        var result: [Passage] = []
        var group: (start: Int, end: Int, lines: [String])?

        func flush() {
            guard let current = group else { return }
            group = nil
            let joined = current.lines.joined(separator: " ")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !joined.isEmpty else { return }
            result.append(Passage(id: startingID + result.count, pageIndex: pageIndex,
                                  range: NSRange(location: current.start, length: current.end - current.start),
                                  text: joined))
        }

        source.enumerateSubstrings(in: NSRange(location: 0, length: source.length),
                                   options: [.byLines]) { line, range, _, _ in
            let content = (line ?? "").trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty else {
                flush()
                return
            }
            if group == nil { group = (range.location, range.location, []) }
            group?.lines.append(content)
            group?.end = range.location + range.length
            let length = group?.lines.reduce(0) { $0 + $1.count + 1 } ?? 0
            let endsSentence = content.last.map { ".?!:;".contains($0) } ?? false
            if length >= maximumLength || (length >= targetLength && endsSentence) { flush() }
        }
        flush()
        return result
    }
}
