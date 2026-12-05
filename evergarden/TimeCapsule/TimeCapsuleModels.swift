//
//  TimeCapsuleModels.swift
//  evergarden
//
//  타임캡슐 모델 · 요청 (evergardenapi.yaml '타임캡슐' 태그 · TC-01 ~ 07)
//  필드 이름은 백엔드 DTO(timecapsule/dto)와 같습니다.
//
//  - 봉인(SEALED) → 조건 충족(UNLOCKABLE) → 열어봄(OPENED)
//    날짜 조건은 서버가 매일 바꾸고, 위치 조건은 앱이 현재 위치를 알려 줘야 바뀌어요(ADR-026)
//  - 목록에는 글 · 사진이 오지 않아요. 열리는 조건(날짜 · 장소 이름)만 와요
//
import Foundation

nonisolated enum TimeCapsuleStatus: String, Decodable, Sendable {
    case sealed = "SEALED"
    case unlockable = "UNLOCKABLE"
    case opened = "OPENED"
}

nonisolated enum CapsuleUnlockType: String, Codable, Sendable {
    case date = "DATE"
    case location = "LOCATION"
}

/// 목록 한 줄
nonisolated struct TimeCapsuleSummary: Decodable, Hashable, Sendable, Identifiable {
    let capsuleId: Int64
    let title: String
    let status: TimeCapsuleStatus
    let unlockType: CapsuleUnlockType
    /// 열어본 캡슐만 (봉인 중이면 nil)
    let thumbnailUrl: URL?
    let createdAt: Date
    let openedAt: Date?
    /// 날짜 조건일 때만
    let unlockDate: DateOnly?
    /// 위치 조건일 때만 (이름을 안 정했으면 nil)
    let placeName: String?

    var id: Int64 { capsuleId }
}

nonisolated extension APIRequest where Payload == [TimeCapsuleSummary], Meta == CursorMeta {
    /// 내 타임캡슐 — 봉인 · 해제 함께, 최신순 (TC-02)
    static func timeCapsules(cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/time-capsules", query: .cursor(cursor, size: size))
    }

    /// 열어본 캡슐만, 최근에 연 순 (TC-06)
    static func openedTimeCapsules(cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/time-capsules/opened", query: .cursor(cursor, size: size))
    }
}

/// 열리는 조건 (상세에만)
nonisolated struct UnlockCondition: Decodable, Hashable, Sendable {
    let type: CapsuleUnlockType
    /// 지금 조건이 충족됐는지
    let satisfied: Bool
    let unlockDate: DateOnly?
    let lat: Double?
    let lng: Double?
    let radiusMeters: Int?
    let placeName: String?
}

/// 상세 — 글 · 사진은 열어본(OPENED) 뒤에만 와요
nonisolated struct TimeCapsuleDetail: Decodable, Hashable, Sendable, Identifiable {
    let capsuleId: Int64
    let title: String
    let status: TimeCapsuleStatus
    let unlockType: CapsuleUnlockType
    let thumbnailUrl: URL?
    let createdAt: Date
    let openedAt: Date?
    let unlockDate: DateOnly?
    let placeName: String?
    let unlockCondition: UnlockCondition
    /// 열어본 뒤에만
    let content: String?
    /// 열어본 뒤에만 (그 전엔 빈 배열)
    let media: [Media]

    var id: Int64 { capsuleId }

    var summary: TimeCapsuleSummary {
        TimeCapsuleSummary(capsuleId: capsuleId, title: title, status: status, unlockType: unlockType,
                           thumbnailUrl: thumbnailUrl, createdAt: createdAt, openedAt: openedAt,
                           unlockDate: unlockDate, placeName: placeName)
    }
}

/// 위치 확인 요청 본문
nonisolated struct CapsuleUnlockCheckRequest: Encodable, Sendable {
    let lat: Double
    let lng: Double
}

/// 만들기 요청 — 열리는 조건은 날짜와 위치 중 하나만 (TC-01)
nonisolated struct TimeCapsuleCreateRequest: Encodable, Sendable {
    let title: String
    let content: String
    let unlockType: CapsuleUnlockType
    /// 날짜 조건일 때 — 오늘보다 뒤
    var unlockDate: DateOnly? = nil
    var unlockLat: Double? = nil
    var unlockLng: Double? = nil
    /// 위치 조건일 때 — 50 이상
    var unlockRadiusMeters: Int? = nil
    var placeName: String? = nil
    /// 올리기를 마친(READY) 사진
    var mediaIds: [Int64] = []
}

nonisolated extension APIRequest where Payload == TimeCapsuleDetail, Meta == EmptyMeta {
    /// 봉인하고 묻기 — 만든 직후는 SEALED (TC-01)
    static func createTimeCapsule(_ body: TimeCapsuleCreateRequest) -> Self {
        .post("/time-capsules", body: body)
    }

    /// 조건 확인 · 열어본 캡슐 다시 보기 (TC-03 · TC-06)
    static func timeCapsule(id: Int64) -> Self {
        .get("/time-capsules/\(id)")
    }

    /// 열기 — UNLOCKABLE일 때만 (TC-05). 아니면 409 CAPSULE_NOT_UNLOCKABLE · CAPSULE_ALREADY_OPENED
    static func openTimeCapsule(id: Int64) -> Self {
        .post("/time-capsules/\(id)/open")
    }
}

nonisolated extension APIRequest where Payload == [TimeCapsuleSummary], Meta == EmptyMeta {
    /// 지금 위치로 위치 조건 캡슐 확인 — 이번에 새로 열 수 있게 된 것만 와요 (TC-04 · ADR-026)
    static func checkCapsuleUnlock(lat: Double, lng: Double) -> Self {
        .post("/time-capsules/unlock-check", body: CapsuleUnlockCheckRequest(lat: lat, lng: lng))
    }
}

nonisolated extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
    /// 삭제 — 봉인 중이어도 지울 수 있어요. 담긴 사진은 지우지 않아요 (TC-07)
    static func deleteTimeCapsule(id: Int64) -> Self {
        .delete("/time-capsules/\(id)")
    }
}

// MARK: - 표시

nonisolated enum CapsuleArt {
    /// 유리병 그림 — 봉인 중엔 씨앗 → 새싹, 열 수 있거나 열었으면 다 자란 싹
    /// (다 자란 병은 알림 목록에 이미 있는 그림을 같이 써요)
    static let seed = "capsule_jar_seed"
    static let sprout = "capsule_jar_sprout"
    static let grown = "notif_capsule_open"
}

nonisolated extension TimeCapsuleSummary {
    /// 열리는 날까지 남은 날 (날짜 조건 · 봉인 중일 때만). 오늘이면 0
    var daysLeft: Int? {
        guard status == .sealed, let unlockDate else { return nil }
        return max(DateOnly.today.days(until: unlockDate), 0)
    }

    /// 묻은 날부터 열리는 날까지 중 지난 비율 (날짜 조건만)
    func waitedFraction(now: Date = Date()) -> Double? {
        guard let unlockDate else { return nil }
        let total = unlockDate.startOfDay().timeIntervalSince(createdAt)
        guard total > 0 else { return 1 }
        return min(max(now.timeIntervalSince(createdAt) / total, 0), 1)
    }

    var jarImage: String {
        switch status {
        case .unlockable, .opened: CapsuleArt.grown
        case .sealed: (waitedFraction() ?? 0.5) < 0.5 ? CapsuleArt.seed : CapsuleArt.sprout
        }
    }
}

// MARK: - 문구

/// 상태 표시 (라벨 · 칠 · 글자색) — 목록 카드와 상세 머리에서 같이 써요
nonisolated extension TimeCapsuleStatus {
    var badge: (label: String, fill: String, text: String) {
        switch self {
        case .unlockable: ("열 수 있음", "#E9A93F", "#3B2A1E")
        case .sealed: ("봉인 중", "#DDE6F0", "#2E4F74")
        case .opened: ("열어봄", "#E3F0DC", "#2F5A27")
        }
    }
}

nonisolated enum CapsuleText {
    /// 묻은 날부터 연 날(또는 지금)까지 — "1년" · "3개월" · "12일" · "하루"
    static func span(from start: Date, to end: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: start, to: end)
        if let years = parts.year, years > 0 { return "\(years)년" }
        if let months = parts.month, months > 0 { return "\(months)개월" }
        if let days = parts.day, days > 1 { return "\(days)일" }
        return "하루"
    }

    /// 편지 끝 서명 — "2025년 가을의 나"
    static func signature(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        let season = switch parts.month ?? 1 {
        case 3...5: "봄"
        case 6...8: "여름"
        case 9...11: "가을"
        default: "겨울"
        }
        return "\(parts.year ?? 0)년 \(season)의 나"
    }

    /// "300m" · "1km" · "1.5km"
    static func meters(_ value: Double) -> String {
        if value < 1000 { return "\(Int(value.rounded()))m" }
        let km = value / 1000
        return km >= 10 || km.rounded() == km ? "\(Int(km.rounded()))km" : String(format: "%.1fkm", km)
    }
}
