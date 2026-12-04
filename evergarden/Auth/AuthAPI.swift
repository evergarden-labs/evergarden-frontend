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

    /// 회원 탈퇴 (AUTH-04). 서버가 계정을 탈퇴 상태로 바꾸고 리프레시 토큰을 모두 폐기해요.
    /// 30일 안에는 같은 소셜 계정으로 복구할 수 있어요 (ADR-054)
    static func withdrawMe() -> Self {
        .delete("/users/me")
    }
}

// MARK: - 오류 details 모양

/// 403 USER_BLOCKED의 details (AUTH-06). 백엔드가 비어 있게 보낼 수도 있어 모두 선택값
nonisolated struct BlockedDetails: Decodable, Sendable {
    let reason: String?
    let blockedAt: Date?
}

/// 403 USER_WITHDRAWN의 details (ADR-054). 30일 유예가 지났으면 details 자체가 없음
nonisolated struct WithdrawnDetails: Decodable, Sendable {
    let restorableUntil: Date?
}

// MARK: - 계정 안내 화면에 보여줄 상황

/// 계정 안내 화면(AuthNotice)의 네 가지 상황 — AUTH-05 · 06 · 07
nonisolated enum AccountNotice: Equatable, Sendable {
    /// 탈퇴 후 30일 안 → 같은 소셜 계정으로 복구 가능
    case restorable(until: Date?, provider: SocialProvider)
    /// 탈퇴 후 30일이 지남 → 이 소셜 계정으로는 더 이상 로그인 못 함
    case restoreExpired
    /// 차단됨 (무기한, 해제될 때까지 — ADR-033)
    case blocked(reason: String?, blockedAt: Date?)
    /// 오래 쉬어서 로그인이 풀림
    case sessionExpired

    /// 403 USER_BLOCKED · USER_WITHDRAWN 오류를 안내 상황으로 바꿉니다. 해당 오류가 아니면 nil
    /// - Parameter provider: 로그인을 시도한 소셜 제공자 (복구할 때 같은 계정으로 다시 확인)
    init?(_ error: ServerError, provider: SocialProvider) {
        let decoder = APIDateCoding.makeDecoder()
        switch error.code {
        case .userBlocked:
            let details = error.details(as: BlockedDetails.self, using: decoder)
            self = .blocked(reason: details?.reason, blockedAt: details?.blockedAt)
        case .userWithdrawn:
            if let until = error.details(as: WithdrawnDetails.self, using: decoder)?.restorableUntil {
                self = .restorable(until: until, provider: provider)
            } else {
                self = .restoreExpired
            }
        default:
            return nil
        }
    }
}
