//
//  AuthSession.swift
//  evergarden
//
//  로그인 토큰을 들고 있고, 만료되면 재발급합니다. (AUTH-05, ADR-055)
//
//  ⚠️ 재발급은 동시에 한 번만:
//  서버는 재발급할 때 리프레시 토큰을 새로 주고 이전 것은 **즉시 폐기**합니다(rotation).
//  요청 여러 개가 동시에 401을 받고 각자 재발급하면, 두 번째부터는 폐기된 토큰을 내밀어
//  REFRESH_TOKEN_EXPIRED → 멀쩡한 사용자가 로그아웃됩니다.
//  그래서 진행 중인 재발급이 있으면 새로 보내지 않고 그 결과를 같이 기다립니다.
//
//  세션이 만료되면(재로그인 필요) `.egSessionExpired` 알림을 보냅니다.
//  화면 쪽은 이 알림을 받아 '계정 안내 · 세션 만료' 화면으로 보냅니다.
//
import Foundation

extension Notification.Name {
    /// 다시 로그인해야 함 (리프레시 토큰 만료·폐기, 토큰 변조 등). 메인 스레드에서 보냅니다.
    static let egSessionExpired = Notification.Name("egSessionExpired")
    /// 쓰는 도중 계정이 차단·탈퇴됨. `object`는 서버 오류(ServerError). 메인 스레드에서 보냅니다.
    static let egAccountRestricted = Notification.Name("egAccountRestricted")
}

actor AuthSession: RequestAuthenticator {
    static let shared = AuthSession()

    private let store: any TokenStore
    /// 재발급 요청 전용 클라이언트 (토큰 자동 처리 없음 → 재발급이 재발급을 부르는 일이 없음)
    private let refreshClient: APIClient

    /// Keychain에서 처음 한 번 읽어 들고 있음
    private var tokens: TokenPair?
    private var loaded = false
    /// 진행 중인 재발급. 있으면 다른 요청들은 이걸 같이 기다림
    private var refreshTask: Task<TokenPair, Error>?

    init(store: any TokenStore = KeychainTokenStore(), refreshClient: APIClient = APIClient()) {
        self.store = store
        self.refreshClient = refreshClient
    }

    // MARK: - 로그인 상태

    /// 저장된 토큰이 있으면 로그인된 것으로 봅니다 (앱 시작 시 확인용).
    /// 토큰이 이미 만료됐을 수도 있지만, 첫 요청에서 조용히 재발급되거나 세션 만료로 처리됩니다.
    var isSignedIn: Bool {
        currentTokens() != nil
    }

    /// 로그인·복구·재발급으로 새 토큰을 받았을 때
    func update(_ newTokens: TokenPair) {
        tokens = newTokens
        loaded = true
        store.save(newTokens)
    }

    /// 로그아웃·탈퇴. 기기에 남은 토큰을 지웁니다 (서버 호출은 부르는 쪽에서)
    func signOut() {
        refreshTask?.cancel()
        refreshTask = nil
        tokens = nil
        loaded = true
        store.clear()
    }

    // MARK: - RequestAuthenticator

    func accessToken() async -> String? {
        currentTokens()?.accessToken
    }

    func refreshAccessToken(rejected: String?) async throws -> String {
        // 1) 그사이 다른 요청이 이미 재발급을 끝냄 → 새 토큰을 그대로 씀
        if let current = currentTokens()?.accessToken, current != rejected {
            return current
        }

        // 2) 재발급이 진행 중 → 같이 기다림
        if let refreshTask {
            return try await refreshTask.value.accessToken
        }

        // 3) 내가 재발급을 시작
        guard let refreshToken = currentTokens()?.refreshToken else {
            await expire()
            throw APIError.server(status: 401, error: ServerError(code: .unauthenticated,
                                                                 message: "다시 로그인해 주세요.",
                                                                 details: nil))
        }

        let client = refreshClient
        let task = Task<TokenPair, Error> {
            try await client.data(.refreshToken(refreshToken))
        }
        refreshTask = task

        do {
            let newTokens = try await task.value
            refreshTask = nil
            update(newTokens)
            return newTokens.accessToken
        } catch let error as APIError {
            refreshTask = nil
            // 리프레시 토큰이 만료·폐기·변조됨 → 다시 로그인. (네트워크 오류는 토큰을 지우지 않음)
            if case .server(401, _) = error { await expire() }
            throw error
        } catch {
            refreshTask = nil
            throw error
        }
    }

    func sessionDidExpire() async {
        await expire()
    }

    func accountDidBecomeRestricted(_ error: ServerError) async {
        // 차단·탈퇴된 계정의 토큰은 더 쓸 수 없으므로 지움. 여러 요청이 동시에 403을 받아도 알림은 한 번만
        let wasSignedIn = currentTokens() != nil
        signOut()
        guard wasSignedIn else { return }
        await MainActor.run {
            NotificationCenter.default.post(name: .egAccountRestricted, object: error)
        }
    }

    // MARK: - 내부

    private func currentTokens() -> TokenPair? {
        if !loaded {
            tokens = store.load()
            loaded = true
        }
        return tokens
    }

    private func expire() async {
        let wasSignedIn = currentTokens() != nil
        signOut()
        // 이미 로그아웃 상태였으면 알림을 또 보내지 않음 (동시에 여러 요청이 실패해도 한 번만)
        guard wasSignedIn else { return }
        await MainActor.run {
            NotificationCenter.default.post(name: .egSessionExpired, object: nil)
        }
    }
}

// MARK: - 인증 요청 정의

/// POST /auth/token/refresh 본문
nonisolated struct RefreshTokenBody: Encodable, Sendable {
    let refreshToken: String
}

nonisolated extension APIRequest where Payload == TokenPair, Meta == EmptyMeta {
    /// 액세스 토큰 재발급 (AUTH-05). 리프레시 토큰도 함께 새로 받습니다
    static func refreshToken(_ refreshToken: String) -> Self {
        .post("/auth/token/refresh", body: RefreshTokenBody(refreshToken: refreshToken), requiresAuth: false)
    }
}
