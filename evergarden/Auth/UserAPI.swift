//
//  UserAPI.swift
//  evergarden
//
//  내 정보 · 온보딩 · 닉네임 (evergardenapi.yaml 마이페이지 · 온보딩 태그)
//
import Foundation

// MARK: - 모델

/// GET /users/me
nonisolated struct MyProfile: Decodable, Equatable, Sendable {
    let userId: Int64
    let nickname: String
    let profileImageUrl: URL?
    let onboardingCompleted: Bool
    let stats: MyStats?
}

/// 마이페이지 기록 현황 (ADR-034 — 기록 · 정원 · 커뮤니티 · 타임캡슐)
nonisolated struct MyStats: Decodable, Equatable, Sendable {
    let archiveCount: Int
    let tripCount: Int
    let visitedRegionCount: Int
    let gardenUnlockedCount: Int
    let gardenTotalCount: Int
    let postCount: Int
    let receivedLikeCount: Int
    let sealedCapsuleCount: Int
    let unlockableCapsuleCount: Int
}

/// PATCH /users/me, /users/me/onboarding 본문. 보내지 않은(nil) 필드는 바꾸지 않습니다
nonisolated struct ProfileUpdateBody: Encodable, Sendable {
    var nickname: String?
    var profileMediaId: Int64?

    // nil인 필드는 JSON에서 아예 빼서 "변경 안 함"이 되게 함
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(nickname, forKey: .nickname)
        try container.encodeIfPresent(profileMediaId, forKey: .profileMediaId)
    }

    private enum CodingKeys: String, CodingKey { case nickname, profileMediaId }
}

nonisolated struct NicknameAvailability: Decodable, Sendable {
    let available: Bool
}

// MARK: - 닉네임 규칙 (ADR-025 · ADR-053)

nonisolated enum NicknameRule {
    static let maxLength = 20

    /// 한글(완성형)·영문·숫자 1~20자. 공백·특수문자·자음/모음 단독은 안 됨
    static func isValid(_ nickname: String) -> Bool {
        nickname.range(of: "^[가-힣a-zA-Z0-9]{1,20}$", options: .regularExpression) != nil
    }
}

// MARK: - 요청

nonisolated extension APIRequest where Payload == MyProfile, Meta == EmptyMeta {
    /// 내 프로필 (MY-01). 앱 시작 시 온보딩 여부 확인에도 씁니다
    static func myProfile() -> Self {
        .get("/users/me")
    }

    /// 초기 설정 완료 (ONB-01). 409 NICKNAME_DUPLICATED · ONBOARDING_ALREADY_COMPLETED
    static func completeOnboarding(nickname: String, profileMediaId: Int64? = nil) -> Self {
        .patch("/users/me/onboarding", body: ProfileUpdateBody(nickname: nickname, profileMediaId: profileMediaId))
    }

    /// 초기 설정 건너뛰기 (ONB-02). 서버가 '여행자####' 닉네임을 정해 줍니다 (ADR-050)
    static func skipOnboarding() -> Self {
        .post("/users/me/onboarding/skip")
    }

    /// 프로필 수정 (MY-02)
    static func updateMyProfile(_ body: ProfileUpdateBody) -> Self {
        .patch("/users/me", body: body)
    }
}

nonisolated extension APIRequest where Payload == NicknameAvailability, Meta == EmptyMeta {
    /// 닉네임 중복 확인 (ONB-03). 미리보기일 뿐 저장을 보장하지 않습니다 (ADR-069)
    static func nicknameAvailability(_ nickname: String) -> Self {
        .get("/users/nickname-availability", query: [URLQueryItem(name: "nickname", value: nickname)])
    }
}
