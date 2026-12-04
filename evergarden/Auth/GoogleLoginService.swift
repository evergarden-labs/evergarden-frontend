//
//  GoogleLoginService.swift
//  evergarden
//
//  Google Sign-In SDK로 구글 액세스 토큰을 받습니다.
//  서버는 tokeninfo로 이 토큰의 aud(발급 대상)가 백엔드 GOOGLE_CLIENT_ID와 같은지 확인합니다 (ADR-062).
//  → 백엔드 GOOGLE_CLIENT_ID는 이 앱이 쓰는 **iOS용** 클라이언트 ID여야 합니다.
//
//  필요한 설정: Secrets.xcconfig의 GOOGLE_IOS_CLIENT_ID_PREFIX
//  (클라이언트 ID에서 '.apps.googleusercontent.com' 앞부분. 돌아오는 URL 스킴도 이 값으로 만들어짐)
//
import Foundation
import UIKit
#if canImport(GoogleSignIn)
import GoogleSignIn
#endif

enum GoogleLoginService {
    /// 앱 시작 시 한 번. 클라이언트 ID가 없으면 설정하지 않습니다
    static func configure() {
        #if canImport(GoogleSignIn)
        guard let prefix = AppSecrets.googleClientIDPrefix, let clientID = AppSecrets.googleClientID else {
            #if DEBUG
            print("⚠️ [Google] 클라이언트 ID가 없어 구글 로그인을 끕니다. Config/Secrets.xcconfig를 확인하세요.")
            #endif
            return
        }
        // SDK는 돌아올 URL 스킴(클라이언트 ID를 거꾸로 쓴 값)이 등록돼 있지 않으면 로그인 시 앱을 종료시킴.
        // 설정이 어긋났으면 구글 로그인만 끄고 앱은 살려 둠
        let expectedScheme = "com.googleusercontent.apps.\(prefix)"
        guard AppSecrets.registeredURLSchemes.contains(expectedScheme) else {
            #if DEBUG
            print("⚠️ [Google] URL 스킴 \(expectedScheme) 이(가) 등록돼 있지 않아 구글 로그인을 끕니다. "
                  + "Secrets.xcconfig의 GOOGLE_IOS_CLIENT_ID_PREFIX에 '.apps.googleusercontent.com' 앞부분만 적었는지 확인하세요.")
            #endif
            return
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        isConfigured = true
        #endif
    }

    /// 구글 로그인 후 돌아올 때 들어오는 주소 처리. 처리했으면 true
    @discardableResult
    static func handleOpenURL(_ url: URL) -> Bool {
        #if canImport(GoogleSignIn)
        guard isConfigured else { return false }
        return GIDSignIn.sharedInstance.handle(url)
        #else
        return false
        #endif
    }

    /// 구글 로그인 → 구글 액세스 토큰
    static func login() async throws -> String {
        #if canImport(GoogleSignIn)
        guard isConfigured else { throw SocialLoginError.notConfigured(.google) }
        guard let presenter = topViewController() else {
            throw SocialLoginError.failed(.google, "로그인 창을 띄울 화면을 찾지 못함")
        }
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            return result.user.accessToken.tokenString
        } catch let error as NSError where error.domain == kGIDSignInErrorDomain && error.code == GIDSignInError.canceled.rawValue {
            throw SocialLoginError.cancelled
        } catch {
            #if DEBUG
            print("🥀 [Google] 로그인 실패: \(error)")
            #endif
            throw SocialLoginError.failed(.google, String(describing: error))
        }
        #else
        throw SocialLoginError.notConfigured(.google)
        #endif
    }

    /// 구글 쪽 로그인 상태를 지웁니다 (우리 서버 로그아웃과 별개)
    static func logout() {
        #if canImport(GoogleSignIn)
        guard isConfigured else { return }
        GIDSignIn.sharedInstance.signOut()
        #endif
    }

    private static var isConfigured = false

    /// 지금 화면 맨 위에 떠 있는 뷰 컨트롤러 (구글 로그인 창을 이 위에 띄움)
    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
