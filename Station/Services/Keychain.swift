import Foundation
import Security

/// 인증키처럼 숨겨야 하는 값을 키체인에 보관한다.
/// 이 기기에서만, 잠금이 풀려 있을 때만 읽을 수 있고 백업으로 다른 기기에 옮겨지지 않는다.
enum Keychain {
    private static let service = Bundle.main.bundleIdentifier ?? "Station"

    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> String? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 빈 값을 주면 항목을 지운다.
    @discardableResult
    static func write(_ value: String, account: String) -> Bool {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty else { return true }
        var q = query(account)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }
}
