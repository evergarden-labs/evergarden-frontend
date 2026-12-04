//
//  MyPageModel.swift
//  evergarden
//
//  마이페이지 상태 (MY-01) — GET /users/me 의 프로필 · 기록 현황 (ADR-034)
//  - 탭에 들어올 때마다 새로 받아요 (다른 탭에서 아카이브 · 캡슐이 늘었을 수 있어서)
//  - 처음 실패 → 화면 전체 오류, 이미 보이는 중 실패 → 토스트
//
import Observation

@Observable
final class MyPageModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var profile: MyProfile?
    private(set) var error: APIError?
    var transientMessage: String?

    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func load() async {
        if profile == nil { phase = .loading }
        do {
            profile = try await client.data(.myProfile())
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if profile == nil {
                error = apiError
                phase = .failed
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    /// 마지막으로 로그인한 소셜 계정 ("Google 계정으로 로그인"). 모르면 nil
    var signInLabel: String? {
        AuthService.lastProvider.map { "\($0.displayName) 계정으로 로그인" }
    }
}
