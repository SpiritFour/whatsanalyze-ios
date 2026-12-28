import Foundation
import Security

/// One value per service in the keychain: this device only, not in backups to
/// other devices, readable after the first unlock (the app may refresh it in
/// the background). Outlives deleting the app, unlike UserDefaults.
enum Keychain {
    private static func query(_ service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "entitlement",
        ]
    }

    static func load<Value: Decodable>(_ service: String) -> Value? {
        var item: CFTypeRef?
        var search = query(service)
        search[kSecReturnData as String] = true
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    static func save(_ value: some Encodable, _ service: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        delete(service)
        var add = query(service)
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(add as CFDictionary, nil)
    }

    static func delete(_ service: String) {
        SecItemDelete(query(service) as CFDictionary)
    }
}
