//
//  SecureStorage.swift
//  WiseFlyer
//
//  Keychain-based secure storage for sensitive game data.
//  Replaces UserDefaults for player IDs and match-sensitive state.
//

import Foundation
import Security

/// Provides Keychain-backed storage for sensitive game data.
struct SecureStorage {

    private static let service = "com.wiseflyer.securestorage"

    // MARK: - String Storage

    /// Store a string value in the Keychain.
    static func setString(_ value: String, forKey key: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        return setData(data, forKey: key)
    }

    /// Retrieve a string value from the Keychain.
    static func getString(forKey key: String) -> String? {
        guard let data = getData(forKey: key) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - Data Storage

    /// Store raw data in the Keychain.
    static func setData(_ data: Data, forKey key: String) -> Bool {
        // Delete any existing item first
        let deleteQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(deleteQuery as CFDictionary)

        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        return status == errSecSuccess
    }

    /// Retrieve raw data from the Keychain.
    static func getData(forKey key: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        guard status == errSecSuccess else { return nil }
        return result as? Data
    }

    /// Remove a value from the Keychain.
    @discardableResult
    static func removeValue(forKey key: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    // MARK: - Bool Storage

    /// Store a boolean value in the Keychain.
    static func setBool(_ value: Bool, forKey key: String) -> Bool {
        return setString(value ? "1" : "0", forKey: key)
    }

    /// Retrieve a boolean value from the Keychain.
    static func getBool(forKey key: String) -> Bool {
        return getString(forKey: key) == "1"
    }

    // MARK: - Migration

    /// Migrate a value from UserDefaults to Keychain (one-time).
    /// Deletes the UserDefaults entry after successful migration.
    static func migrateFromUserDefaults(key: String) {
        // Already migrated if Keychain has the value
        if getString(forKey: key) != nil { return }

        if let value = UserDefaults.standard.string(forKey: key) {
            if setString(value, forKey: key) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }
}
