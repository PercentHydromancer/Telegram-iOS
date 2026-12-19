import Foundation
import Security

struct DeviceSession: Codable {
    let server: String
    let number: String
    let token: String

    private static var query: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:Bundle.main.bundleIdentifier ?? "org.dwelgram.mobile",
         kSecAttrAccount as String:"active-session"]
    }

    static func restore() -> DeviceSession? {
        var request = query
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func clear() {
        SecItemDelete(query as CFDictionary)
    }

    func save() -> Bool {
        guard let data = try? JSONEncoder().encode(self) else { return false }
        var attributes = Self.query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        Self.clear()
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}
