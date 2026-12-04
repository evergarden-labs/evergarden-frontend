//
//  NaverLoginService.swift
//  evergarden
//
//  네이버 아이디로 로그인 SDK(NidThirdPartyLogin)로 네이버 액세스 토큰을 받습니다.
//  서버는 이 토큰으로 네이버 프로필을 조회해서 성공하면 통과시킵니다 (백엔드 NaverAuthClient).
//
//  흐름: 네이버 앱이 있으면 네이버 앱으로, 없으면 앱 안 브라우저로 로그인 (SDK 기본 동작)
//
//  필요한 설정:
//  - Secrets.xcconfig: NAVER_CLIENT_ID, NAVER_CLIENT_SECRET
//  - App.xcconfig: NAVER_URL_SCHEME (네이버 개발자센터에 같은 값 등록)
//
import Foundation
#if canImport(NidThirdPartyLogin)
import NidThirdPartyLogin
#endif

enum NaverLoginService {
    /// 앱 시작 시 한 번. 키가 없으면 초기화하지 않습니다
    static func configure() {
        #if canImport(NidThirdPartyLogin)
        guard let config = AppSecrets.naver else {
            #if DEBUG
            print("⚠️ [Naver] 클라이언트 ID·시크릿이 없어 네이버 로그인을 끕니다. Config/Secrets.xcconfig를 확인하세요.")
            #endif
            return
        }
        NidOAuth.shared.initialize(
            appName: "EverGarden",
            clientId: config.clientID,
            clientSecret: config.clientSecret,
            urlScheme: config.urlScheme
        )
        isConfigured = true
        #endif
    }

    /// 네이버 앱에서 로그인하고 돌아올 때 들어오는 주소 처리. 처리했으면 true
    @discardableResult
    static func handleOpenURL(_ url: URL) -> Bool {
        #if canImport(NidThirdPartyLogin)
        guard isConfigured else { return false }
        return NidOAuth.shared.handleURL(url)
        #else
        return false
        #endif
    }

    /// 네이버 로그인 → 네이버 액세스 토큰
    static func login() async throws -> String {
        #if canImport(NidThirdPartyLogin)
        guard isConfigured else { throw SocialLoginError.notConfigured(.naver) }
        do {
            return try await withCheckedThrowingContinuation { continuation in
                NidOAuth.shared.requestLogin { result in
                    continuation.resume(with: result.map(\.accessToken.tokenString).mapError { $0 as Error })
                }
            }
        } catch let error as NidError {
            if case .clientError(.canceledByUser) = error { throw SocialLoginError.cancelled }
            #if DEBUG
            print("🥀 [Naver] 로그인 실패: \(error)")
            #endif
            throw SocialLoginError.failed(.naver, String(describing: error))
        }
        #else
        throw SocialLoginError.notConfigured(.naver)
        #endif
    }

    /// 네이버 쪽에 저장된 토큰을 지웁니다 (우리 서버 로그아웃과 별개)
    static func logout() {
        #if canImport(NidThirdPartyLogin)
        guard isConfigured else { return }
        NidOAuth.shared.logout()
        #endif
    }

    private static var isConfigured = false
}
