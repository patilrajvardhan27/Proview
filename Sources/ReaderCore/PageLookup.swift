import Foundation

/// Resolves what a person typed into a "go to page" field.
public enum PageLookup {
    /// - Parameters:
    ///   - input: a 1-based page number or a page label (e.g. "iv").
    ///   - pageCount: number of pages in the document.
    ///   - label: returns the document's label for a zero-based index, if any.
    /// - Returns: zero-based page index, or nil when nothing matches.
    public static func index(for input: String, pageCount: Int, label: (Int) -> String?) -> Int? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, pageCount > 0 else { return nil }
        // Labels win over raw numbers so documents with roman-numbered front matter behave naturally.
        if let match = (0..<pageCount).first(where: { label($0)?.caseInsensitiveCompare(text) == .orderedSame }) {
            return match
        }
        if let number = Int(text), (1...pageCount).contains(number) {
            return number - 1
        }
        return nil
    }
}
