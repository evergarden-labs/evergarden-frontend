//
//  KakaoLoginService.swift
//  evergarden
//
//  카카오 SDK로 로그인해서 카카오 액세스 토큰을 받습니다.
//  서버는 이 토큰의 app_id가 우리 카카오 앱인지 확인합니다 (ADR-062, 백엔드 KAKAO_APP_ID).
//
//  흐름:
//  1. 카카오톡이 설치돼 있으면 카카오톡으로 로그인
//  2. 없으면(또는 열기 실패 NotSupported) → 카카오계정(웹)으로 로그인
//  3. 사용자가 취소하면 SocialLoginError.cancelled
//
//  ⚠️ 설치 여부를 먼저 확인하는 이유: SDK는 카카오톡을 유니버설 링크(https)로 여는데,
//     카카오톡이 없어도 이 링크는 '열기 성공'이 되어 사파리에 "카카오톡을 설치하세요" 페이지가 뜨고
//     오류가 오지 않습니다. 그래서 NotSupported만 기다리면 계정 로그인으로 넘어가지 못합니다.
//
import Foundation
import UIKit
#if canImport(KakaoSDKUser)
import KakaoSDKAuth
import KakaoSDKCommon
import KakaoSDKUser
#endif

enum KakaoLoginService {
    /// 앱 시작 시 한 번. 키가 없으면(Secrets.xcconfig 미설정) 초기화하지 않습니다
    static func configure() {
        #if canImport(KakaoSDKUser)
        guard let appKey = AppSecrets.kakaoNativeAppKey else {
            #if DEBUG
            print("⚠️ [Kakao] 네이티브 앱 키가 없어 카카오 로그인을 끕니다. Config/Secrets.xcconfig를 확인하세요.")
            #endif
            return
        }
        KakaoSDK.initSDK(appKey: appKey)
        isConfigured = true
        #endif
    }

    /// 카카오톡에서 로그인하고 앱으로 돌아올 때 들어오는 주소 처리. 처리했으면 true
    @discardableResult
    static func handleOpenURL(_ url: URL) -> Bool {
        #if canImport(KakaoSDKUser)
        guard isConfigured, AuthApi.isKakaoTalkLoginUrl(url) else { return false }
        return AuthController.handleOpenUrl(url: url)
        #else
        return false
        #endif
    }

    /// 카카오 로그인 → 카카오 액세스 토큰
    static func login() async throws -> String {
        #if canImport(KakaoSDKUser)
        guard isConfigured else { throw SocialLoginError.notConfigured(.kakao) }
        do {
            guard isKakaoTalkInstalled else {
                return try await loginWithKakaoAccount()
            }
            do {
                return try await loginWithKakaoTalk()
            } catch let error as SdkError where error.isClientFailure(.NotSupported) {
                // 설치돼 있지만 실행에 실패 → 카카오계정 로그인
                return try await loginWithKakaoAccount()
            }
        } catch let error as SdkError where error.isClientFailure(.Cancelled) {
            throw SocialLoginError.cancelled
        } catch let error as SocialLoginError {
            throw error
        } catch {
            #if DEBUG
            logFailure(error)
            #endif
            throw SocialLoginError.failed(.kakao, String(describing: error))
        }
        #else
        throw SocialLoginError.notConfigured(.kakao)
        #endif
    }

    /// 카카오 쪽 로그인 상태도 지웁니다 (우리 서버 로그아웃과 별개, 실패해도 무시)
    static func logout() async {
        #if canImport(KakaoSDKUser)
        guard isConfigured else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            UserApi.shared.logout { _ in continuation.resume() }
        }
        #endif
    }

    // MARK: - 내부

    private static var isConfigured = false

    /// 카카오톡 앱이 설치돼 있는지. Info.plist LSApplicationQueriesSchemes에 kakaokompassauth가 있어야 함
    private static var isKakaoTalkInstalled: Bool {
        guard let url = URL(string: "kakaokompassauth://authorize") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    #if canImport(KakaoSDKUser)
    private static func loginWithKakaoTalk() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            UserApi.shared.loginWithKakaoTalk { token, error in
                continuation.resume(with: result(token, error))
            }
        }
    }

    private static func loginWithKakaoAccount() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            UserApi.shared.loginWithKakaoAccount { token, error in
                continuation.resume(with: result(token, error))
            }
        }
    }

    #if DEBUG
    /// 카카오 SDK 오류를 종류별로 자세히 찍음 (Xcode 콘솔에서 원인 확인용)
    private static func logFailure(_ error: Error) {
        guard let sdkError = error as? SdkError else {
            print("🥀 [Kakao] 로그인 실패 (SDK 오류 아님): \(error)")
            return
        }
        if sdkError.isClientFailed {
            let (reason, message) = sdkError.getClientError()
            print("🥀 [Kakao] ClientFailed reason=\(reason) message=\(message ?? "-")")
        } else if sdkError.isAuthFailed {
            let (reason, info) = sdkError.getAuthError()
            print("🥀 [Kakao] AuthFailed reason=\(reason) error=\(info?.error.rawValue ?? "-") description=\(info?.errorDescription ?? "-")")
        } else if sdkError.isApiFailed {
            let (reason, info) = sdkError.getApiError()
            print("🥀 [Kakao] ApiFailed reason=\(reason) code=\(info?.code.rawValue ?? 0) msg=\(info?.msg ?? "-")")
        } else {
            print("🥀 [Kakao] 로그인 실패: \(sdkError)")
        }
    }
    #endif

    private static func result(_ token: OAuthToken?, _ error: Error?) -> Result<String, Error> {
        if let error { return .failure(error) }
        if let accessToken = token?.accessToken { return .success(accessToken) }
        return .failure(SdkError(reason: .Unknown, message: "토큰 없이 로그인이 끝났어요"))
    }
    #endif
}

#if canImport(KakaoSDKUser)
private extension SdkError {
    func isClientFailure(_ reason: ClientFailureReason) -> Bool {
        guard isClientFailed else { return false }
        return getClientError().reason == reason
    }
}
#endif
