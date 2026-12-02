//
//  AppSession.swift
//  evergarden
//
//  앱 전체의 로그인 상태. 첫 화면을 무엇으로 보여줄지 정합니다.
//
//    launching → (저장된 토큰 확인) → signedOut  : 로그인 화면
//                                   → signedIn   : 탭 화면 (온보딩이 필요하면 온보딩부터)
//
//  세션이 만료되면(AuthSession이 .egSessionExpired 알림) 로그인 화면으로 돌아갑니다.
//
import Observation
import SwiftUI

@Observable
final class AppSession {
    enum Phase: Equatable {
        /// 저장된 로그인을 확인하는 중 (아주 짧음)
        case launching
        /// 로그인 화면
        case signedOut
        /// 로그인됨. `needsOnboarding`이면 초기 설정 화면부터
        case signedIn(needsOnboarding: Bool)
    }

    private(set) var phase: Phase = .launching
    /// 세션 만료로 로그인 화면에 돌아왔는지 (안내 문구용)
    private(set) var didExpire = false

    @ObservationIgnored private var expiredObserver: NSObjectProtocol?

    init() {
        expiredObserver = NotificationCenter.default.addObserver(
            forName: .egSessionExpired, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleSessionExpired()
            }
        }
    }

    /// 앱 시작 시 한 번. 저장된 토큰이 있으면 바로 탭 화면으로
    func bootstrap() async {
        guard phase == .launching else { return }
        // 온보딩 여부는 다음 단계(GET /users/me)에서 확인합니다. 지금은 토큰이 있으면 들어갑니다
        phase = await AuthService.isSignedIn ? .signedIn(needsOnboarding: false) : .signedOut
    }

    /// 로그인 화면에서 로그인에 성공했을 때
    func didSignIn(_ result: AuthResult) {
        didExpire = false
        phase = .signedIn(needsOnboarding: !result.onboardingCompleted)
    }

    /// 마이페이지의 로그아웃
    func signOut() async {
        await AuthService.signOut()
        didExpire = false
        phase = .signedOut
    }

    private func handleSessionExpired() {
        guard case .signedIn = phase else { return }
        didExpire = true
        phase = .signedOut
    }
}
