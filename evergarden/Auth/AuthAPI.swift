//
//  AuthAPI.swift
//  evergarden
//
//  인증 요청 정의 (evergardenapi.yaml 인증 태그)
//  토큰 재발급(/auth/token/refresh)은 Network/Auth/AuthSession.swift에 있습니다.
//
import Foundation

/// 로그인·복구 결과 (AuthResult = TokenPair + 가입 여부)
nonisolated struct AuthResult: Decodable, Equatable, Sendable {
    let accessToken: String
    let refreshToken: String
    /// 이번 요청으로 회원가입이 일어났으면 true (AUTH-01)
    let isNewUser: Bool
    /// false면 온보딩(초기 설정) 화면으로 보냅니다
    let onboardingCompleted: Bool

    var tokens: TokenPair { TokenPair(accessToken: accessToken, refreshToken: refreshToken) }
}

/// POST /auth/social/{provider}, /auth/restore/{provider} 본문
nonisolated struct SocialTokenBody: Encodable, Sendable {
    let socialAccessToken: String
}

nonisolated extension APIRequest where Payload == AuthResult, Meta == EmptyMeta {
    /// 소셜 로그인 · 회원가입 (AUTH-01 · AUTH-02 · AUTH-06)
    /// - 403 USER_BLOCKED: `details.reason`, `details.blockedAt`
    /// - 403 USER_WITHDRAWN: 유예 중이면 `details.restorableUntil` → 복구 권유
    static func socialLogin(_ provider: SocialProvider, socialAccessToken: String) -> Self {
        .post("/auth/social/\(provider.rawValue)",
              body: SocialTokenBody(socialAccessToken: socialAccessToken),
              requiresAuth: false)
    }

    /// 탈퇴한 계정 복구 (AUTH-07). 30일이 지났으면 400 RESTORE_PERIOD_EXPIRED
    static func restoreAccount(_ provider: SocialProvider, socialAccessToken: String) -> Self {
        .post("/auth/restore/\(provider.rawValue)",
              body: SocialTokenBody(socialAccessToken: socialAccessToken),
              requiresAuth: false)
    }
}

nonisolated extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
    /// 로그아웃 (AUTH-03). 서버의 리프레시 토큰을 모두 폐기합니다
    static func logout() -> Self {
        .post("/auth/logout")
    }
}

// MARK: - 오류 details 모양

/// 403 USER_BLOCKED의 details (AUTH-06)
nonisolated struct BlockedDetails: Decodable, Sendable {
    let reason: String?
    let blockedAt: Date?
}

/// 403 USER_WITHDRAWN의 details (ADR-054). 유예가 지났으면 nil
nonisolated struct WithdrawnDetails: Decodable, Sendable {
    let restorableUntil: Date?
}
