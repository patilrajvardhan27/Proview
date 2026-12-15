import CryptoKit
import Foundation

/// Per-document reading state persisted between launches.
public struct DocumentState: Codable, Equatable, Sendable {
    public var lastPage: Int
    public var bookmarks: BookmarkSet

    public init(lastPage: Int = 0, bookmarks: BookmarkSet = BookmarkSet()) {
        self.lastPage = lastPage
        self.bookmarks = bookmarks
    }
}

/// Stores reading state keyed by a hash of the file location, so the
/// preferences file never contains readable file paths.
public final class DocumentStateStore: @unchecked Sendable {
    public static let shared = DocumentStateStore(defaults: .standard)

    private let defaults: UserDefaults
    private let prefix = "documentState."
    private let lock = NSLock()

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func state(for url: URL) -> DocumentState {
        lock.withLock {
            guard let data = defaults.data(forKey: key(for: url)),
                  let state = try? JSONDecoder().decode(DocumentState.self, from: data) else {
                return DocumentState()
            }
            return state
        }
    }

    public func save(_ state: DocumentState, for url: URL) {
        lock.withLock {
            guard let data = try? JSONEncoder().encode(state) else { return }
            defaults.set(data, forKey: key(for: url))
        }
    }

    public func removeState(for url: URL) {
        lock.withLock { defaults.removeObject(forKey: key(for: url)) }
    }

    /// Forgets the reading position and bookmarks of every document.
    public func removeAll() {
        lock.withLock {
            for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
                defaults.removeObject(forKey: key)
            }
        }
    }

    /// Whether any document has stored reading state.
    public var hasStoredState: Bool {
        lock.withLock { defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix(prefix) } }
    }

    func key(for url: URL) -> String {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        let digest = SHA256.hash(data: Data(path.utf8))
        return prefix + digest.map { String(format: "%02x", $0) }.joined()
    }
}
