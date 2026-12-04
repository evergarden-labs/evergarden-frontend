//
//  RootView.swift
//  evergarden
//
//  로그인 상태에 따라 첫 화면을 고릅니다.
//
import SwiftUI

struct RootView: View {
    @Environment(AppSession.self) private var appSession

    var body: some View {
        Group {
            switch appSession.phase {
            case .launching:
                // 저장된 토큰을 읽는 아주 짧은 순간. 깜빡임이 없도록 바탕색만
                Color.EG.background.ignoresSafeArea()

            case .signedOut:
                LoginView()
                    .transition(.opacity)

            case .notice(let notice):
                AccountNoticeView(notice: notice)
                    .transition(.opacity)

            case .signedIn(needsOnboarding: true):
                OnboardingView()
                    .transition(.opacity)

            case .signedIn(needsOnboarding: false):
                ContentView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: appSession.phase)
        .task { await appSession.bootstrap() }
    }
}
