//
//  AuthService.swift
//  evergarden
//
//  로그인 · 복구 · 로그아웃 흐름을 한곳에 모았습니다. 화면은 이 함수들만 부릅니다.
//
//  로그인: 소셜 SDK 토큰 → POST /auth/social/{provider} → 우리 토큰 저장(Keychain)
//
//  실패할 수 있는 것:
//  - SocialLoginError.cancelled   사용자가 창을 닫음 → 아무것도 안 보여줌
//  - SocialLoginError.notConfigured / .failed   SDK 문제
//  - APIError 401 SOCIAL_AUTH_FAILED   서버가 소셜 토큰을 거부 (키·앱 설정 불일치 등)
//  - APIError 403 USER_BLOCKED   차단 안내 (details: 사유·시점)
//  - APIError 403 USER_WITHDRAWN   탈퇴 계정 → 복구 권유 (details: restorableUntil)
//
import Foundation

enum AuthService {
    /// 소셜 로그인. 성공하면 토큰이 저장되고, 결과로 온보딩이 필요한지 알려줍니다
    static func signIn(with provider: SocialProvider) async throws -> AuthResult {
        let socialToken = try await socialAccessToken(for: provider)
        let result = try await APIClient.shared.data(.socialLogin(provider, socialAccessToken: socialToken))
        await AuthSession.shared.update(result.tokens)
        lastProvider = provider
        return result
    }

    /// 탈퇴 후 30일 안의 계정 복구. 같은 소셜 계정으로 다시 확인합니다
    static func restore(with provider: SocialProvider) async throws -> AuthResult {
        let socialToken = try await socialAccessToken(for: provider)
        let result = try await APIClient.shared.data(.restoreAccount(provider, socialAccessToken: socialToken))
        await AuthSession.shared.update(result.tokens)
        lastProvider = provider
        return result
    }

    /// 로그아웃. 서버 호출이 실패해도(오프라인 등) 기기의 토큰은 지웁니다
    static func signOut() async {
        try? await APIClient.shared.execute(.logout())
        await clearLocalSession()
    }

    /// 회원 탈퇴. 서버가 실패하면 오류를 그대로 던지고 기기의 로그인은 그대로 둬요.
    /// 성공하면 서버 토큰은 이미 폐기돼서 /auth/logout은 부르지 않아요
    /// (부르면 403 USER_WITHDRAWN이 와서 '탈퇴한 계정' 안내가 떠요)
    static func withdraw() async throws {
        try await APIClient.shared.execute(.withdrawMe())
        await clearLocalSession()
    }

    /// 기기의 토큰과 소셜 SDK 로그인을 지움. 소셜 연결(unlink)은 끊지 않아요 — 30일 안 복구에 같은 계정이 필요해서
    private static func clearLocalSession() async {
        await AuthSession.shared.signOut()
        switch lastProvider {
        case .kakao: await KakaoLoginService.logout()
        case .naver: NaverLoginService.logout()
        case .google: GoogleLoginService.logout()
        case nil: break
        }
        lastProvider = nil
    }

    /// 저장된 로그인이 있는지 (앱 시작 시 첫 화면 결정용)
    static var isSignedIn: Bool {
        get async { await AuthSession.shared.isSignedIn }
    }

    /// 마지막으로 로그인한 제공자. 로그아웃 시 그 SDK도 정리하고,
    /// 로그인 중 탈퇴 상태가 되면 복구할 때 이 제공자로 다시 확인합니다
    private(set) static var lastProvider: SocialProvider? {
        get { UserDefaults.standard.string(forKey: "auth.lastProvider").flatMap(SocialProvider.init(rawValue:)) }
        set { UserDefaults.standard.set(newValue?.rawValue, forKey: "auth.lastProvider") }
    }

    // MARK: - 내부

    private static func socialAccessToken(for provider: SocialProvider) async throws -> String {
        switch provider {
        case .kakao:
            return try await KakaoLoginService.login()
        case .naver:
            return try await NaverLoginService.login()
        case .google:
            return try await GoogleLoginService.login()
        }
    }
}
