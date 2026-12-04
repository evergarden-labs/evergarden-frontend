//
//  AppSession.swift
//  evergarden
//
//  앱 전체의 로그인 상태. 첫 화면을 무엇으로 보여줄지 정합니다.
//
//    launching → 저장된 토큰 없음                → signedOut  : 로그인 화면
//              → 토큰 있음 → GET /users/me      → signedIn   : 탭 화면 (온보딩 전이면 온보딩부터)
//
//    signedIn  → 세션 만료(.egSessionExpired)         → notice(.sessionExpired)
//              → 차단·탈퇴됨(.egAccountRestricted)    → notice(.blocked / .restorable / .restoreExpired)
//    signedOut → 로그인 시도가 차단·탈퇴로 막힘          → notice(...)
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
        /// 계정 안내 화면 (차단 · 탈퇴 복구 · 세션 만료)
        case notice(AccountNotice)
        /// 로그인됨. `needsOnboarding`이면 초기 설정 화면부터
        case signedIn(needsOnboarding: Bool)
    }

    private(set) var phase: Phase = .launching
    /// 내 프로필. 앱 시작·온보딩 완료 때 채워집니다 (오프라인으로 시작하면 nil일 수 있음)
    private(set) var profile: MyProfile?

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .egSessionExpired, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleSessionExpired() }
        })
        observers.append(center.addObserver(forName: .egAccountRestricted, object: nil, queue: .main) { [weak self] note in
            let error = note.object as? ServerError
            MainActor.assumeIsolated { self?.handleAccountRestricted(error) }
        })
    }

    /// 앱 시작 시 한 번
    func bootstrap() async {
        guard phase == .launching else { return }

        #if DEBUG
        // 개발용: 실행 옵션 `-EGDebugScreen <이름>`으로 첫 화면을 바로 띄움 (서버 없이 화면 확인)
        switch UserDefaults.standard.string(forKey: "EGDebugScreen") {
        case "login": phase = .signedOut; return
        case "onboarding": phase = .signedIn(needsOnboarding: true); return
        case "main": phase = .signedIn(needsOnboarding: false); return
        case "notice-restore": phase = .notice(.restorable(until: Date().addingTimeInterval(19 * 86_400), provider: .kakao)); return
        case "notice-expired": phase = .notice(.restoreExpired); return
        case "notice-blocked": phase = .notice(.blocked(reason: "스팸·광고 반복 게시", blockedAt: Date().addingTimeInterval(-86_400))); return
        case "notice-session": phase = .notice(.sessionExpired); return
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
        } catch let error as APIError where error.kind == .forbidden {
            // 차단·탈퇴면 accountDidBecomeRestricted 알림이 계정 안내로 보냄. 그 밖의 403은 로그인 화면
            if case .launching = phase { phase = .signedOut }
        } catch {
            // 오프라인 등으로 확인 못 함 → 일단 탭 화면으로 (각 화면이 오류를 보여줌)
            phase = .signedIn(needsOnboarding: false)
        }
    }

    /// 로그인(또는 계정 복구)에 성공했을 때
    func didSignIn(_ result: AuthResult) {
        phase = .signedIn(needsOnboarding: !result.onboardingCompleted)
    }

    /// 로그인 시도가 차단·탈퇴로 막혔을 때
    func showNotice(_ notice: AccountNotice) {
        phase = .notice(notice)
    }

    /// 계정 안내에서 '로그인 화면으로'
    func showLogin() {
        phase = .signedOut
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
        phase = .signedOut
    }

    /// 마이페이지의 회원 탈퇴. 실패하면 오류를 던지고 로그인은 그대로예요
    func withdraw() async throws {
        try await AuthService.withdraw()
        profile = nil
        phase = .signedOut
    }

    // MARK: - 알림 처리

    private func handleSessionExpired() {
        guard case .signedIn = phase else { return }
        profile = nil
        phase = .notice(.sessionExpired)
    }

    private func handleAccountRestricted(_ error: ServerError?) {
        profile = nil
        // 쓰는 도중 탈퇴 상태가 됐다면 마지막으로 로그인한 제공자로 복구를 권함 (지금은 카카오만 있음)
        let provider = AuthService.lastProvider ?? .kakao
        if let error, let notice = AccountNotice(error, provider: provider) {
            phase = .notice(notice)
        } else {
            phase = .signedOut
        }
    }
}
