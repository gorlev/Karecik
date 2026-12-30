import Foundation
import Security

/// Named secrets. The upload keys are "s3Secret" and "customToken".
public protocol SecretStoring: Sendable {
    func get(_ name: String) -> String?
    /// nil or an empty string removes the secret. False when the store refused.
    @discardableResult func set(_ value: String?, for name: String) -> Bool
}

/// The login Keychain, the only place secrets are kept.
public struct SecretStore: SecretStoring {
    public static let shared = SecretStore()
    private let service: String

    public init(service: String = "Karecik") { self.service = service }

    public func get(_ name: String) -> String? {
        var query = base(name)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult public func set(_ value: String?, for name: String) -> Bool {
        guard let value, !value.isEmpty else {
            let status = SecItemDelete(base(name) as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data = [kSecValueData: Data(value.utf8)] as CFDictionary
        let status = SecItemUpdate(base(name) as CFDictionary, data)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        var item = base(name)
        item[kSecValueData] = Data(value.utf8)
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    private func base(_ name: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: name]
    }
}
