import Foundation

/// Turns the model's short answer into the single line ProView writes on the page.
///
/// The text comes from a model that read an untrusted document, so it is treated as plain
/// text only: control characters and line breaks become spaces, it is kept to one line of
/// bounded length, and it is only ever drawn on the page, never acted on.
public enum AnswerLine {
    public static let maximumLength = 200
    public static let marker = "* "

    /// The answer as one clean line without the marker, or nil when there is nothing to write.
    public static func clean(_ text: String?) -> String? {
        guard var line = OutlineLabel.clean(text) else { return nil }
        // The model was asked not to add its own bullet, but may anyway.
        while let first = line.first, "*•-–—".contains(first) {
            line = line.dropFirst().trimmingCharacters(in: .whitespaces)
        }
        guard !line.isEmpty else { return nil }
        if line.count > maximumLength {
            let cut = line.prefix(maximumLength - 1)
            let atWord = cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut
            line = atWord.trimmingCharacters(in: .whitespaces) + "…"
        }
        return line
    }

    /// The line as written on the page: "* answer".
    public static func written(_ text: String?) -> String? {
        clean(text).map { marker + $0 }
    }
}
