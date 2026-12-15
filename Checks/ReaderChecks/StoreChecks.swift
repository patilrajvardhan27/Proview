import Foundation
import ReaderCore

enum StoreChecks {
    static func run(_ r: CheckRunner) {
        let suite = "reader-checks-\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else {
            r.expect(false, "could not create defaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DocumentStateStore(defaults: defaults)
        let url = URL(fileURLWithPath: "/tmp/private-name.pdf")
        r.expectEqual(store.state(for: url), DocumentState(), "default state")
        store.save(DocumentState(lastPage: 4, bookmarks: BookmarkSet(pages: [2])), for: url)
        r.expectEqual(store.state(for: url).lastPage, 4, "round trip")
        let keys = defaults.dictionaryRepresentation().keys
        r.expect(!keys.contains { $0.contains("private-name") }, "file path is not stored in clear text")
        store.removeState(for: url)
        r.expectEqual(store.state(for: url), DocumentState(), "removal")
    }
}
