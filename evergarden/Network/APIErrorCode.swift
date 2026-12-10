//
//  APIErrorCode.swift
//  evergarden
//
//  서버 오류 코드 (docs/error-codes.md, 총 57개)
//  문서에 없는 코드가 와도 앱이 죽지 않도록 enum이 아니라 문자열을 감싼 구조체로 둡니다.
//  화면에서 분기할 때는 `if error.code == .tripNotFound` 처럼 씁니다.
//
import Foundation

nonisolated struct APIErrorCode: RawRepresentable, Hashable, Sendable, Decodable, CustomStringConvertible {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    init(_ rawValue: String) { self.rawValue = rawValue }

    init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }

    var description: String { rawValue }

    // MARK: 400 — 잘못된 요청
    static let invalidRequest = Self("INVALID_REQUEST")
    static let invalidDateRange = Self("INVALID_DATE_RANGE")
    static let invalidShareTarget = Self("INVALID_SHARE_TARGET")
    static let regionRequired = Self("REGION_REQUIRED")
    static let invalidUnlockCondition = Self("INVALID_UNLOCK_CONDITION")
    static let restorePeriodExpired = Self("RESTORE_PERIOD_EXPIRED")
    static let invalidMediaFormat = Self("INVALID_MEDIA_FORMAT")
    static let mediaTooLarge = Self("MEDIA_TOO_LARGE")
    static let mediaUploadIncomplete = Self("MEDIA_UPLOAD_INCOMPLETE")
    static let locationMismatch = Self("LOCATION_MISMATCH")
    static let locationAccuracyTooLow = Self("LOCATION_ACCURACY_TOO_LOW")
    static let regionNotDetermined = Self("REGION_NOT_DETERMINED")

    // MARK: 401 — 인증 오류
    static let unauthenticated = Self("UNAUTHENTICATED")
    static let tokenExpired = Self("TOKEN_EXPIRED")
    static let tokenInvalid = Self("TOKEN_INVALID")
    static let refreshTokenExpired = Self("REFRESH_TOKEN_EXPIRED")
    static let socialAuthFailed = Self("SOCIAL_AUTH_FAILED")
    static let adminCredentialsInvalid = Self("ADMIN_CREDENTIALS_INVALID")

    // MARK: 403 — 권한 오류
    static let forbidden = Self("FORBIDDEN")
    static let notResourceOwner = Self("NOT_RESOURCE_OWNER")
    static let notCollaborator = Self("NOT_COLLABORATOR")
    static let collaborationClosed = Self("COLLABORATION_CLOSED")
    static let userBlocked = Self("USER_BLOCKED")
    static let userWithdrawn = Self("USER_WITHDRAWN")
    static let adminOnly = Self("ADMIN_ONLY")

    // MARK: 404 — 리소스 없음
    static let userNotFound = Self("USER_NOT_FOUND")
    static let tripNotFound = Self("TRIP_NOT_FOUND")
    static let tripPlaceNotFound = Self("TRIP_PLACE_NOT_FOUND")
    static let placeNotFound = Self("PLACE_NOT_FOUND")
    static let regionNotFound = Self("REGION_NOT_FOUND")
    static let archiveNotFound = Self("ARCHIVE_NOT_FOUND")
    static let archiveItemNotFound = Self("ARCHIVE_ITEM_NOT_FOUND")
    static let archiveDecorationNotFound = Self("ARCHIVE_DECORATION_NOT_FOUND")
    static let mediaNotFound = Self("MEDIA_NOT_FOUND")
    static let timeCapsuleNotFound = Self("TIME_CAPSULE_NOT_FOUND")
    static let postNotFound = Self("POST_NOT_FOUND")
    static let commentNotFound = Self("COMMENT_NOT_FOUND")
    static let reportNotFound = Self("REPORT_NOT_FOUND")
    static let regionVisitNotFound = Self("REGION_VISIT_NOT_FOUND")
    static let notificationNotFound = Self("NOTIFICATION_NOT_FOUND")
    static let notFound = Self("NOT_FOUND")

    // MARK: 409 — 중복 요청 · 상태 충돌
    static let duplicateRequest = Self("DUPLICATE_REQUEST")
    static let alreadyLiked = Self("ALREADY_LIKED")
    static let notLiked = Self("NOT_LIKED")
    static let alreadyReported = Self("ALREADY_REPORTED")
    static let alreadyInvited = Self("ALREADY_INVITED")
    static let alreadyCollaborator = Self("ALREADY_COLLABORATOR")
    static let tripArchiveAlreadyLinked = Self("TRIP_ARCHIVE_ALREADY_LINKED")
    static let tripDaysHavePlaces = Self("TRIP_DAYS_HAVE_PLACES")
    static let socialAccountAlreadyLinked = Self("SOCIAL_ACCOUNT_ALREADY_LINKED")
    static let onboardingAlreadyCompleted = Self("ONBOARDING_ALREADY_COMPLETED")
    static let nicknameDuplicated = Self("NICKNAME_DUPLICATED")
    static let capsuleNotUnlockable = Self("CAPSULE_NOT_UNLOCKABLE")
    static let capsuleAlreadyOpened = Self("CAPSULE_ALREADY_OPENED")
    static let reportAlreadyReviewed = Self("REPORT_ALREADY_REVIEWED")

    // MARK: 500 · 503 — 서버 오류
    static let internalError = Self("INTERNAL_ERROR")
    static let tourAPIUnavailable = Self("TOUR_API_UNAVAILABLE")
    /// 캡슐 장소 찾기 — 카카오 로컬이 응답하지 않음
    static let placeSearchUnavailable = Self("PLACE_SEARCH_UNAVAILABLE")
}
