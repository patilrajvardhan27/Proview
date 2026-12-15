import Foundation
import ReaderCore

enum LinkPolicyChecks {
    static func run(_ r: CheckRunner) {
        func decision(_ string: String) -> LinkPolicy.Decision? {
            URL(string: string).map(LinkPolicy.evaluate)
        }
        func isBlocked(_ string: String) -> Bool {
            if case .block = decision(string) { return true }
            return false
        }
        r.expect(!isBlocked("https://example.com/a?b=c"), "https allowed")
        r.expect(!isBlocked("HTTP://example.com"), "scheme is case-insensitive")
        r.expect(!isBlocked("mailto:someone@example.com"), "mailto allowed")
        r.expect(isBlocked("file:///etc/passwd"), "file blocked")
        r.expect(isBlocked("javascript:alert(1)"), "javascript blocked")
        r.expect(isBlocked("x-apple-helpviewer://x"), "custom app scheme blocked")
        r.expect(isBlocked("smb://server/share"), "network share blocked")
        r.expect(isBlocked("https://user:pass@example.com"), "embedded credentials blocked")
        r.expect(isBlocked("https:///path-only"), "missing host blocked")
        r.expect(isBlocked("https://example.com/" + String(repeating: "a", count: 3000)), "very long blocked")
        if let url = URL(string: "https://xn--pple-43d.com") {
            r.expect(LinkPolicy.hasLookalikeRisk(url), "punycode host flagged")
        }
        if let url = URL(string: "https://apple.com") {
            r.expect(!LinkPolicy.hasLookalikeRisk(url), "ASCII host not flagged")
        }
    }
}
