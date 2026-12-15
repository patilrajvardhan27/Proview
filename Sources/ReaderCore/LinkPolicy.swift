import Foundation

/// Decides what happens when a link inside a document is activated.
/// Documents are untrusted input, so only a small set of schemes may leave the app,
/// and only after the person confirms the full destination.
public enum LinkPolicy {
    public enum Decision: Equatable {
        /// May be opened after explicit confirmation.
        case confirm(URL)
        /// Must never be opened; carries a human-readable reason.
        case block(String)
    }

    public static let allowedSchemes: Set<String> = ["http", "https", "mailto"]
    static let maximumLength = 2048

    public static func evaluate(_ url: URL) -> Decision {
        guard let scheme = url.scheme?.lowercased() else {
            return .block("The link has no destination type.")
        }
        guard allowedSchemes.contains(scheme) else {
            return .block("Links of type “\(scheme):” are blocked because they can open files or launch apps.")
        }
        guard url.absoluteString.count <= maximumLength else {
            return .block("The link is unusually long and was blocked.")
        }
        if scheme != "mailto" {
            guard let host = url.host, !host.isEmpty else {
                return .block("The web link has no host.")
            }
            if url.user != nil || url.password != nil {
                return .block("The link embeds credentials, a common phishing technique.")
            }
        }
        return .confirm(url)
    }

    /// True when the host uses internationalised characters that can imitate a familiar domain.
    public static func hasLookalikeRisk(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return !host.unicodeScalars.allSatisfy(\.isASCII) || host.split(separator: ".").contains { $0.hasPrefix("xn--") }
    }
}
