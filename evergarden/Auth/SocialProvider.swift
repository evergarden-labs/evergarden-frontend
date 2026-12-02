//
//  SocialProvider.swift
//  evergarden
//
//  소셜 로그인 제공자 (evergardenapi.yaml components/parameters/Provider: google · kakao · naver)
//
import Foundation

nonisolated enum SocialProvider: String, CaseIterable, Sendable {
    case kakao
    case naver
    case google

    /// 화면에 보이는 이름
    var displayName: String {
        switch self {
        case .kakao: return "카카오"
        case .naver: return "네이버"
        case .google: return "Google"
        }
    }
}

/// 소셜 SDK 단계에서 난 오류 (우리 서버 오류는 APIError)
nonisolated enum SocialLoginError: Error, Equatable, Sendable {
    /// 사용자가 로그인 창을 닫음 → 아무것도 보여주지 않음
    case cancelled
    /// 키가 설정되지 않았거나 아직 붙이지 않은 제공자
    case notConfigured(SocialProvider)
    /// SDK가 실패함
    case failed(SocialProvider, String)
}

extension SocialLoginError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .cancelled:
            return nil
        case .notConfigured(let provider):
            return "\(provider.displayName) 로그인을 아직 쓸 수 없어요."
        case .failed(let provider, _):
            return "\(provider.displayName) 로그인에 실패했어요. 잠시 후 다시 시도해 주세요."
        }
    }
}
