import Foundation
import Security

/// Keychain-only storage for connected widget API tokens (never written to UserDefaults or JSON).
public final class KeychainStore: @unchecked Sendable {
    public static let shared = KeychainStore()
    private let serviceName: String

    public init(serviceName: String = "com.tilebar.app.tokens") {
        self.serviceName = serviceName
    }

    @discardableResult
    public func setToken(_ token: String, for service: ConnectedService) -> Bool {
        setSecret(token, account: service.keychainAccount)
    }

    public func token(for service: ConnectedService) -> String? {
        secret(account: service.keychainAccount)
    }

    @discardableResult
    public func removeToken(for service: ConnectedService) -> Bool {
        deleteSecret(account: service.keychainAccount)
    }

    public func configuredServices() -> [ConnectedService] {
        ConnectedService.allCases.filter { token(for: $0)?.isEmpty == false }
    }

    @discardableResult
    public func setSecret(_ value: String, account: String) -> Bool {
        let data = Data(value.utf8)
        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(baseQuery as CFDictionary)
        var addQuery = baseQuery
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
    }

    public func secret(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    public func deleteSecret(account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
