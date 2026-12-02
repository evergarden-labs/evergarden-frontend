//
//  LoginView.swift
//  evergarden
//
//  로그인 (소셜 전용) · AUTH-01/02 — 디자인 캔버스 '1 인증 · 온보딩 › Main'
//  - 처음이면 자동으로 가입됩니다 (서버가 isNewUser로 알려줌)
//  - ID·비밀번호 로그인, 회원가입 폼은 없습니다 (ADR-010)
//
import SwiftUI

struct LoginView: View {
    @Environment(AppSession.self) private var appSession

    /// 지금 로그인 중인 제공자 (그 버튼에 진행 표시, 나머지 버튼은 잠금)
    @State private var signingIn: SocialProvider?
    @State private var toast: EGToast?

    var body: some View {
        ZStack(alignment: .top) {
            hero
            titleBlock
                .padding(.top, 52)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .bottom) { sheet }
        .egPixelBackground(.garden)
        .egToast($toast, bottomInset: 24)
    }

    // MARK: - 위: 정원 그림 + 로고

    private var hero: some View {
        Image("login_garden_hero")
            .resizable()
            .interpolation(.none)
            .scaledToFill()
            .frame(maxWidth: .infinity)
            .frame(height: 420)
            .clipped()
            .ignoresSafeArea(edges: .top)
            .accessibilityHidden(true)
    }

    private var titleBlock: some View {
        VStack(spacing: 10) {
            Text("EverGarden")
                .font(.egDisplay(58, relativeTo: .largeTitle))
                .kerning(-1)
                .foregroundStyle(Color.EG.textOnDark)
                // 갈색 외곽선 (시안의 text-shadow 6방향)
                .shadow(color: Color.EG.outline, radius: 0, x: 0, y: 3)
                .shadow(color: Color.EG.outline, radius: 0, x: 3, y: 0)
                .shadow(color: Color.EG.outline, radius: 0, x: -3, y: 0)
                .shadow(color: Color.EG.outline, radius: 0, x: 0, y: -3)
                .shadow(color: Color.EG.outline, radius: 0, x: 3, y: 5)
                .shadow(color: Color.EG.outline, radius: 0, x: -3, y: 5)
                .accessibilityAddTraits(.isHeader)

            Text("여행의 추억이 자라는 정원")
                .font(.egBody(15, .bold))
                .foregroundStyle(Color.EG.textTitle)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.EG.surface.opacity(0.85)))
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    // MARK: - 아래: 로그인 시트

    private var sheet: some View {
        VStack(spacing: 14) {
            if appSession.didExpire {
                EGBanner(.info, "오래 쉬어서 로그인이 풀렸어요. 다시 로그인해 주세요.")
            }

            Text("소셜 계정으로 시작하기")
                .font(.egPageTitle)
                .foregroundStyle(Color.EG.textBody)
                .padding(.bottom, 6)

            ForEach(SocialProvider.allCases, id: \.self) { provider in
                socialButton(provider)
            }

            Text("처음이라면 자동으로 가입돼요.\n탈퇴 후 30일 안에는 같은 계정으로 **계정 복구**가 가능해요.")
                .font(.egCaption)
                .lineSpacing(5)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.EG.textSecondary)
                .padding(.top, 10)

            // TODO: 이용약관 · 개인정보 처리방침 주소가 정해지면 링크로 바꿉니다
            Text("계속하면 이용약관 및 개인정보 처리방침에 동의하게 됩니다.")
                .font(.egCaptionSmall)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.EG.textSecondary)
                .padding(.top, 14)
        }
        .padding(.top, 72)
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                .fill(Color.EG.background)
                .ignoresSafeArea(edges: .bottom)
        )
        // 시트 위에 걸터앉은 마스코트
        .overlay(alignment: .top) {
            Image("mascot_fairy")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 104)
                .offset(y: -64)
                .accessibilityHidden(true)
        }
    }

    private func socialButton(_ provider: SocialProvider) -> some View {
        Button {
            Task { await signIn(with: provider) }
        } label: {
            HStack(spacing: 10) {
                if signingIn == provider {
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
                Text("\(provider.displayName)로 시작하기")
            }
        }
        .buttonStyle(SocialLoginButtonStyle(fill: provider.loginFill, foreground: provider.loginForeground))
        .disabled(signingIn != nil)
    }

    // MARK: - 동작

    private func signIn(with provider: SocialProvider) async {
        signingIn = provider
        defer { signingIn = nil }

        do {
            let result = try await AuthService.signIn(with: provider)
            appSession.didSignIn(result)
        } catch SocialLoginError.cancelled {
            // 사용자가 창을 닫음 → 아무것도 안 함
        } catch let error as APIError {
            handle(error)
        } catch {
            toast = EGToast(error.localizedDescription)
        }
    }

    private func handle(_ error: APIError) {
        switch error.code {
        case .userBlocked, .userWithdrawn:
            // TODO: '계정 안내' 화면(AuthNotice)이 생기면 사유·차단 시점·복구 기한과 함께 그 화면으로 보냅니다
            toast = EGToast(error.userMessage, duration: 5)
        default:
            guard error.kind != .cancelled else { return }
            toast = EGToast(error.userMessage)
        }
    }
}

// MARK: - 소셜 버튼 모양

/// 공통 버튼 규칙(갈색 테두리 + 단단한 그림자)에 제공자 브랜드 색을 입힌 버튼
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

private extension SocialProvider {
    var loginFill: Color {
        switch self {
        case .kakao: return Color(hex: "#FEE500")
        case .naver: return Color(hex: "#03C75A")
        case .google: return .white
        }
    }

    var loginForeground: Color {
        switch self {
        case .kakao: return Color(hex: "#191919")
        case .naver: return Color(hex: "#0B2A16")
        case .google: return .EG.textTitle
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

#Preview("로그인") {
    let _ = EGFont.registerAll()
    LoginView()
        .environment(AppSession())
}
