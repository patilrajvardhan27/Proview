import Foundation
import ReaderCore
import Security

/// Stores each AI provider's API key in the login keychain, never in preferences or logs.
/// Calls without a provider act on the one chosen for question search.
enum KeychainStore {
    private static let account = "api-key"

    /// The Anthropic key keeps its original item name, so keys saved before other
    /// providers existed are still found.
    private static func service(for provider: AIProvider) -> String {
        (Bundle.main.bundleIdentifier ?? "ProView") + "." + provider.rawValue
    }

    private static func query(_ provider: AIProvider) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service(for: provider),
         kSecAttrAccount as String: account]
    }

    /// Keys already read this session. macOS may ask for the login keychain password when an
    /// app reads a secret (always, for builds that aren't Developer ID signed), so each key is
    /// read from the keychain once and then kept in memory until ProView quits.
    private static var cache: [AIProvider: String] = [:]
    /// Platforms whose keychain prompt was cancelled; automatic sends don't ask again.
    private static var declined: Set<AIProvider> = []

    /// The saved key. `automatic` reads (sending a document as it opens) never ask for the
    /// keychain password again after it was cancelled once this session.
    static func loadKey(for provider: AIProvider = AppPreferences.questionProvider, automatic: Bool = false) -> String? {
        if let key = cache[provider] { return key }
        if automatic, declined.contains(provider) { return nil }
        var lookup = query(provider)
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data,
              let key = String(data: data, encoding: .utf8), !key.isEmpty else {
            if status == errSecUserCanceled || status == errSecAuthFailed { declined.insert(provider) }
            return nil
        }
        cache[provider] = key
        declined.remove(provider)
        return key
    }

    /// Replaces any stored key. Returns false if the keychain refused the write.
    @discardableResult
    static func save(_ key: String, for provider: AIProvider = AppPreferences.questionProvider) -> Bool {
        // Update in place first, so a failed write never leaves the person without their old key.
        let changes: [String: Any] = [kSecValueData as String: Data(key.utf8)]
        cache[provider] = nil
        let updated = SecItemUpdate(query(provider) as CFDictionary, changes as CFDictionary)
        if updated == errSecSuccess {
            cache[provider] = key
            return true
        }
        guard updated == errSecItemNotFound else { return false }
        var item = query(provider)
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlocked
        item[kSecAttrLabel as String] = "ProView – \(provider.company) API key"
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { return false }
        cache[provider] = key
        declined.remove(provider)
        return true
    }

    static func deleteKey(for provider: AIProvider = AppPreferences.questionProvider) {
        cache[provider] = nil
        SecItemDelete(query(provider) as CFDictionary)
    }

    /// Whether a key is stored. Asks only for the item's attributes, never its secret,
    /// so checking (e.g. in Settings) doesn't trigger a keychain password prompt.
    static func hasKey(for provider: AIProvider = AppPreferences.questionProvider) -> Bool {
        var lookup = query(provider)
        lookup[kSecReturnAttributes as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(lookup as CFDictionary, nil) == errSecSuccess
    }

    static var hasKey: Bool { hasKey() }
}
