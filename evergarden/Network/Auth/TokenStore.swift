//
//  TokenStore.swift
//  evergarden
//
//  액세스·리프레시 토큰을 Keychain에 저장합니다.
//  - UserDefaults가 아니라 Keychain: 토큰은 그 자체로 로그인 자격증명이라 암호화된 곳에 둡니다.
//  - 이 기기에서만, 첫 잠금 해제 이후 읽을 수 있게 저장합니다(백업·다른 기기로 넘어가지 않음).
//
import Foundation
import Security

/// 서버가 발급하는 토큰 한 쌍 (evergardenapi.yaml TokenPair)
/// 액세스 토큰 만료 30분, 리프레시 토큰 만료 7일. 재발급하면 둘 다 바뀝니다.
nonisolated struct TokenPair: Codable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
}

nonisolated protocol TokenStore: Sendable {
    func load() -> TokenPair?
    func save(_ tokens: TokenPair)
    func clear()
}

nonisolated struct KeychainTokenStore: TokenStore {
    var service = "com.evergarden.auth"
    var account = "tokens"

    func load() -> TokenPair? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(TokenPair.self, from: data)
    }

    func save(_ tokens: TokenPair) {
        guard let data = try? JSONEncoder().encode(tokens) else { return }

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(baseQuery.merging(attributes) { $1 } as CFDictionary, nil)
        }
        #if DEBUG
        // 저장 실패가 조용히 묻히지 않게. -34018(errSecMissingEntitlement)은 서명 없이 빌드한 앱에서 남
        if status != errSecSuccess {
            print("🥀 [Keychain] 토큰 저장 실패 status=\(status)")
        }
        #endif
    }

    func clear() {
        SecItemDelete(baseQuery as CFDictionary)
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }
}

/// 테스트·미리보기용 메모리 저장소
nonisolated final class InMemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: TokenPair?

    init(_ tokens: TokenPair? = nil) { self.tokens = tokens }

    func load() -> TokenPair? { lock.withLock { tokens } }
    func save(_ tokens: TokenPair) { lock.withLock { self.tokens = tokens } }
    func clear() { lock.withLock { tokens = nil } }
}
