import Foundation
import Security

public enum KeychainStorageError: Error, Equatable, Sendable {
    case operationFailed(OSStatus)
    case unexpectedItem
}

/// Non-synchronizing generic password items scoped to the current app's data protection Keychain.
public actor KeychainSecureStorage: SecureStorage {
    public init() {}

    public func read(_ key: SecureStorageKey) throws -> Data? {
        try Task.checkCancellation()
        var query = attributes(key)
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        try requireSuccess(status)
        guard let data = result as? Data else { throw KeychainStorageError.unexpectedItem }
        return data
    }

    public func write(_ data: Data, for key: SecureStorageKey) throws {
        try Task.checkCancellation()
        let query = attributes(key)
        let value = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, value as CFDictionary)
        if status != errSecItemNotFound {
            try requireSuccess(status)
            return
        }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        try requireSuccess(SecItemAdd(item as CFDictionary, nil))
    }

    public func remove(_ key: SecureStorageKey) throws {
        let status = SecItemDelete(attributes(key) as CFDictionary)
        if status != errSecItemNotFound {
            try requireSuccess(status)
        }
    }

    private func attributes(_ key: SecureStorageKey) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: key.service,
            kSecAttrAccount as String: key.account,
            kSecAttrSynchronizable as String: false,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    private func requireSuccess(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw KeychainStorageError.operationFailed(status) }
    }
}
