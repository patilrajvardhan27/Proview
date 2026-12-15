import Foundation

/// Tidies table-of-contents titles from PDFs.
public enum OutlineLabel {
    /// The title as one line: line breaks, tabs and control characters (Word writes
    /// soft line breaks as U+000B) become single spaces, and the ends are trimmed.
    /// Nil when nothing visible is left, as with the empty headings Word exports as " ".
    public static func clean(_ label: String?) -> String? {
        guard let label else { return nil }
        let spaced = label.unicodeScalars.map { scalar -> String in
            CharacterSet.controlCharacters.contains(scalar) || CharacterSet.whitespacesAndNewlines.contains(scalar)
                || scalar.properties.generalCategory == .format ? " " : String(scalar)
        }.joined()
        let words = spaced.split(separator: " ", omittingEmptySubsequences: true)
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}
