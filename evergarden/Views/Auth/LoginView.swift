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

            // 주소는 LegalLinks에서 — 비어 있으면 링크 없이 글자만, 누르면 사파리로 열려요
            Text(LegalLinks.consentNotice)
                .font(.egCaptionSmall)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.EG.textSecondary)
                .tint(Color.EG.greenText)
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
        SocialLoginButton(provider: provider,
                          title: "\(provider.displayName)로 시작하기",
                          isLoading: signingIn == provider) {
            Task { await signIn(with: provider) }
        }
        .disabled(signingIn != nil)
    }

    // MARK: - 동작

    private func signIn(with provider: SocialProvider) async {
        signingIn = provider
        defer { signingIn = nil }
        // 성공 → 탭/온보딩, 차단·탈퇴 → 계정 안내 화면, 그 밖의 실패 → 토스트
        if let message = await SocialSignInFlow.signIn(with: provider, appSession: appSession) {
            toast = EGToast(message)
        }
    }
}

#Preview("로그인") {
    let _ = EGFont.registerAll()
    LoginView()
        .environment(AppSession())
}
