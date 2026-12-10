//
//  SocialLoginButton.swift
//  evergarden
//
//  소셜 로그인 버튼 (로그인 화면 · 계정 안내의 세션 만료에서 같이 씀)
//  공통 버튼 규칙(갈색 테두리 + 단단한 그림자)에 제공자 브랜드 색을 입힙니다.
//
import SwiftUI

struct SocialLoginButton: View {
    let provider: SocialProvider
    /// 보통 `provider.loginLabel` (각 회사 버튼 가이드의 문구)
    let title: String
    var isLoading = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isLoading {
                    ProgressView()
                        .tint(provider.loginForeground)
                        .frame(width: 22, height: 22)
                } else {
                    Image(provider.loginIconName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: provider.loginIconSize, height: provider.loginIconSize)
                        .frame(width: 22, height: 22)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .buttonStyle(SocialLoginButtonStyle(fill: provider.loginFill, foreground: provider.loginForeground))
    }
}

/// 소셜 로그인 공통 흐름: 성공하면 앱 상태를 바꾸고, 차단·탈퇴면 계정 안내로 보냅니다.
/// 실패 문구는 돌려줘서 각 화면이 토스트로 보여줍니다 (취소면 nil).
@MainActor
enum SocialSignInFlow {
    static func signIn(with provider: SocialProvider, appSession: AppSession) async -> String? {
        do {
            let result = try await AuthService.signIn(with: provider)
            appSession.didSignIn(result)
            return nil
        } catch SocialLoginError.cancelled {
            return nil
        } catch let error as APIError {
            if let serverError = error.serverError, let notice = AccountNotice(serverError, provider: provider) {
                appSession.showNotice(notice)
                return nil
            }
            return error.kind == .cancelled ? nil : error.userMessage
        } catch {
            return error.localizedDescription
        }
    }
}

// MARK: - 모양

private struct SocialLoginButtonStyle: ButtonStyle {
    let fill: Color
    let foreground: Color

    func makeBody(configuration: Configuration) -> some View {
        SocialLoginButtonBody(configuration: configuration, fill: fill, foreground: foreground)
    }
}

private struct SocialLoginButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let fill: Color
    let foreground: Color

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        let depth: CGFloat = 4

        configuration.label
            .font(.egBody(16, .bold, relativeTo: .headline))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .offset(y: pressed ? depth : 0)
            .background(Capsule().fill(Color.EG.outline).offset(y: depth))
            .opacity(isEnabled ? 1 : 0.6)
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

extension SocialProvider {
    /// 버튼 문구 — 각 회사 버튼 가이드에 있는 문구로 맞춰요
    /// - 카카오: "카카오 로그인" (가이드의 완성형 레이블)
    /// - 네이버: "네이버 로그인"
    /// - 구글: "Sign in with Google"의 한국어 "Google 계정으로 로그인"
    var loginLabel: String {
        switch self {
        case .kakao: return "카카오 로그인"
        case .naver: return "네이버 로그인"
        case .google: return "Google 계정으로 로그인"
        }
    }
}

private extension SocialProvider {
    var loginFill: Color {
        switch self {
        case .kakao: return Color(hex: "#FEE500")
        case .naver: return Color(hex: "#03C75A")
        case .google: return .white
        }
    }

    /// 글자 색 — 카카오: 검정 85%, 네이버: 흰색, 구글: #1F1F1F (각 가이드 값)
    var loginForeground: Color {
        switch self {
        case .kakao: return .black.opacity(0.85)
        case .naver: return .white
        case .google: return Color(hex: "#1F1F1F")
        }
    }

    var loginIconName: String {
        switch self {
        case .kakao: return "login_icon_kakao"
        case .naver: return "login_icon_naver"
        case .google: return "login_icon_google"
        }
    }

    var loginIconSize: CGFloat {
        switch self {
        case .kakao: return 22
        case .naver: return 18
        case .google: return 20
        }
    }
}
