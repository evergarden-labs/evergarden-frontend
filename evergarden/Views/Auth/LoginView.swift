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
        GeometryReader { proxy in
            // 세로가 짧은 폰(iPhone SE · 큰 글씨)에서는 시트 · 요정 · 로고를 조금씩 줄여요
            let fullHeight = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            let metrics = fullHeight < Self.compactHeight ? LoginMetrics.compact : .regular

            VStack(spacing: 0) {
                // 위: 시트가 차지하고 남은 자리 전부. 로고는 그 안에서(요정이 걸터앉는 자리를 빼고) 가운데에
                titleBlock(metrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, metrics.mascotOverhang + 8)
                    .background(alignment: .bottom) { hero }

                // 아래: 로그인 시트 — 글자가 눌려 잘리지 않게 자기 높이를 다 써요 (남는 자리는 위 칸이 가져가요)
                sheet(metrics)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .egPixelBackground(.garden)
        .egToast($toast, bottomInset: 24)
    }

    /// 이보다 세로가 짧으면 줄인 배치 (iPhone 17 약 874pt, iPhone SE 667pt)
    private static let compactHeight: CGFloat = 760
    /// 시트 위쪽 둥근 모서리 — 그 뒤로도 정원 그림이 보이게 그림을 이만큼 더 길게
    private static let sheetCorner: CGFloat = 32

    // MARK: - 위: 정원 그림 + 로고

    /// 상태 표시줄 뒤부터 시트 모서리 아래까지. 아래(언덕) 기준으로 잘라요
    private var hero: some View {
        GeometryReader { proxy in
            // 칸보다 sheetCorner만큼 길게 그려서 아래로 삐져나오게 — 시트가 그 위를 덮어요
            Image("login_garden_hero")
                .resizable()
                .interpolation(.none)
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height + Self.sheetCorner, alignment: .bottom)
                .clipped()
        }
        .ignoresSafeArea(edges: .top)
        .accessibilityHidden(true)
    }

    private func titleBlock(_ metrics: LoginMetrics) -> some View {
        VStack(spacing: 10) {
            Text("EverGarden")
                .font(.egDisplay(metrics.logo, relativeTo: .largeTitle))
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

    private func sheet(_ metrics: LoginMetrics) -> some View {
        VStack(spacing: metrics.buttonGap) {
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
                .padding(.top, metrics.captionTop)

            // 주소는 LegalLinks에서 — 비어 있으면 링크 없이 글자만, 누르면 사파리로 열려요
            Text(LegalLinks.consentNotice)
                .font(.egCaptionSmall)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.EG.textSecondary)
                .tint(Color.EG.greenText)
                .padding(.top, 14)
        }
        .padding(.top, metrics.sheetTop)
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: Self.sheetCorner, topTrailingRadius: Self.sheetCorner, style: .continuous)
                .fill(Color.EG.background)
                .ignoresSafeArea(edges: .bottom)
        )
        // 시트 위에 걸터앉은 마스코트
        .overlay(alignment: .top) {
            Image("mascot_fairy")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: metrics.mascotWidth)
                .offset(y: -metrics.mascotOverhang)
                .accessibilityHidden(true)
        }
    }

    /// 화면 높이에 따라 달라지는 크기
    private struct LoginMetrics {
        let logo: CGFloat
        let sheetTop: CGFloat
        let buttonGap: CGFloat
        let captionTop: CGFloat
        let mascotWidth: CGFloat
        /// 요정이 시트 위로 튀어나온 높이
        let mascotOverhang: CGFloat

        static let regular = LoginMetrics(logo: 58, sheetTop: 72, buttonGap: 14, captionTop: 10,
                                          mascotWidth: 104, mascotOverhang: 64)
        static let compact = LoginMetrics(logo: 48, sheetTop: 54, buttonGap: 10, captionTop: 4,
                                          mascotWidth: 80, mascotOverhang: 48)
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
