//
//  AppSession.swift
//  evergarden
//
//  앱 전체의 로그인 상태. 첫 화면을 무엇으로 보여줄지 정합니다.
//
//    launching → 저장된 토큰 없음                → signedOut  : 로그인 화면
//              → 토큰 있음 → GET /users/me      → signedIn   : 탭 화면 (온보딩 전이면 온보딩부터)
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
    /// 내 프로필. 앱 시작·온보딩 완료 때 채워집니다 (오프라인으로 시작하면 nil일 수 있음)
    private(set) var profile: MyProfile?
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

    /// 앱 시작 시 한 번
    func bootstrap() async {
        guard phase == .launching else { return }

        #if DEBUG
        // 개발용: 실행 옵션 `-EGDebugScreen login|onboarding|main`으로 첫 화면을 바로 띄움 (서버 없이 화면 확인)
        switch UserDefaults.standard.string(forKey: "EGDebugScreen") {
        case "login": phase = .signedOut; return
        case "onboarding": phase = .signedIn(needsOnboarding: true); return
        case "main": phase = .signedIn(needsOnboarding: false); return
        default: break
        }
        #endif

        guard await AuthService.isSignedIn else {
            phase = .signedOut
            return
        }

        do {
            let profile = try await APIClient.shared.data(.myProfile())
            self.profile = profile
            phase = .signedIn(needsOnboarding: !profile.onboardingCompleted)
        } catch let error as APIError where error.kind == .unauthorized {
            // 토큰이 만료·폐기됨 (재발급도 실패) → 로그인 화면
            phase = .signedOut
        } catch {
            // 오프라인 등으로 확인 못 함 → 일단 탭 화면으로 (각 화면이 오류를 보여줌)
            phase = .signedIn(needsOnboarding: false)
        }
    }

    /// 로그인 화면에서 로그인에 성공했을 때
    func didSignIn(_ result: AuthResult) {
        didExpire = false
        phase = .signedIn(needsOnboarding: !result.onboardingCompleted)
    }

    /// 온보딩(완료 또는 건너뛰기)을 마쳤을 때
    func didFinishOnboarding(_ profile: MyProfile) {
        self.profile = profile
        phase = .signedIn(needsOnboarding: false)
    }

    /// 마이페이지의 로그아웃
    func signOut() async {
        await AuthService.signOut()
        profile = nil
        didExpire = false
        phase = .signedOut
    }

    private func handleSessionExpired() {
        guard phase != .signedOut else { return }
        if case .signedIn = phase { didExpire = true }
        profile = nil
        phase = .signedOut
    }
}
