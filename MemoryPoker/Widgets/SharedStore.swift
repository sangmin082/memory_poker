import Foundation
import Security

/// 앱과 위젯이 함께 보는 작은 저장소.
/// 같은 팀의 앱끼리 나누는 키체인 그룹을 쓴다. App Group은 개발자 사이트에서 사람이 직접 등록해야 해서 쓰지 않는다.
enum SharedStore {
    /// "팀ID.com.memorypoker.game.shared" — 앱과 위젯의 Info.plist에 같은 값이 들어 있다
    private static var group: String? {
        Bundle.main.object(forInfoDictionaryKey: "SharedKeychainGroup") as? String
    }

    private static func query() -> [CFString: Any] {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "com.memorypoker.game.widget",
            kSecAttrAccount: "snapshot",
        ]
        if let group { query[kSecAttrAccessGroup] = group }
        return query
    }

    static func load() -> WidgetSnapshot? {
        var query = query()
        query[kSecReturnData] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    @discardableResult
    static func save(_ snapshot: WidgetSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        // 잠금 화면 위젯도 읽을 수 있어야 한다
        let value: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]
        let status = SecItemUpdate(query() as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(query().merging(value) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}
