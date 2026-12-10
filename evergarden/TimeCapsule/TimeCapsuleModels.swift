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
//  - 나 또는 다른 사람 한 명에게 보낼 수 있어요. 다른 사람과 주고받은 캡슐만 sender · recipient가 있어요
//    받는 사람만 열 수 있고, 보낸 사람은 받는 사람이 연 뒤에야 내용을 봐요
//    지우면 내 목록에서만 빠져요 (둘 다 지우면 서버에서 사라져요)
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
    /// 보낸 사람 — 나에게 쓴 캡슐이면 nil
    let sender: PostAuthor?
    /// 받는 사람 — 나에게 쓴 캡슐이면 nil
    let recipient: PostAuthor?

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

    /// 내가 다른 사람에게 보낸 캡슐, 최신순 — 나에게 쓴 것 · 내가 지운 것은 빠져요
    static func sentTimeCapsules(cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/time-capsules/sent", query: .cursor(cursor, size: size))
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
    let sender: PostAuthor?
    let recipient: PostAuthor?
    let unlockCondition: UnlockCondition
    /// 열어본 뒤에만
    let content: String?
    /// 열어본 뒤에만 (그 전엔 빈 배열)
    let media: [Media]

    var id: Int64 { capsuleId }

    var summary: TimeCapsuleSummary {
        TimeCapsuleSummary(capsuleId: capsuleId, title: title, status: status, unlockType: unlockType,
                           thumbnailUrl: thumbnailUrl, createdAt: createdAt, openedAt: openedAt,
                           unlockDate: unlockDate, placeName: placeName, sender: sender, recipient: recipient)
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
    /// 받는 사람 — 비우면 나에게. 활성 회원이 아니면 404 USER_NOT_FOUND
    var recipientUserId: Int64? = nil
}

/// 카카오 로컬로 찾은 생활 장소 — 아파트 · 학교 · 가게 · 주소 (GET /places/local-search)
nonisolated struct LocalPlace: Codable, Hashable, Sendable, Identifiable {
    let name: String
    /// 도로명, 없으면 지번
    let address: String
    /// 카카오 분류 마지막 단계("아파트", "카페"). 주소로 찾았으면 nil
    let category: String?
    let lat: Double
    let lng: Double

    var id: String { "\(name)|\(lat)|\(lng)" }
}

nonisolated extension APIRequest where Payload == [LocalPlace], Meta == EmptyMeta {
    /// 캡슐 열릴 장소 찾기 — 카카오맵 검색과 같은 결과 (관광지 목록엔 없는 곳까지). 기준 좌표가 있으면 함께
    static func searchLocalPlaces(query: String, near: (lat: Double, lng: Double)? = nil) -> Self {
        .get("/places/local-search", query: .optional([
            ("query", query),
            ("lat", near.map { String($0.lat) }),
            ("lng", near.map { String($0.lng) }),
        ]))
    }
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
    /// 내 목록에서 지우기 — 봉인 중이어도 지울 수 있어요. 담긴 사진은 지우지 않아요 (TC-07)
    /// 받는 사람 · 보낸 사람이 각자 자기 목록에서만 지워요
    static func deleteTimeCapsule(id: Int64) -> Self {
        .delete("/time-capsules/\(id)")
    }
}

// MARK: - 역할

/// 이 캡슐에서 나는 누구인지
nonisolated enum CapsuleRole: Sendable {
    /// 나에게 쓴 캡슐
    case toSelf
    /// 다른 사람이 나에게 보낸 캡슐
    case received
    /// 내가 다른 사람에게 보낸 캡슐 — 열 수 없고, 받는 사람이 열기 전엔 내용도 못 봐요
    case sent
}

nonisolated extension TimeCapsuleSummary {
    /// 내 사용자 id를 모르면(프로필을 아직 못 받았으면) 받은 쪽으로 봐요 — 보낸 캡슐은 '보낸 캡슐' 탭에서만 와요
    func role(myUserId: Int64?) -> CapsuleRole {
        guard let sender, let recipient, sender.userId != recipient.userId else { return .toSelf }
        return sender.userId == myUserId ? .sent : .received
    }
}

nonisolated extension TimeCapsuleDetail {
    func role(myUserId: Int64?) -> CapsuleRole { summary.role(myUserId: myUserId) }
}

// MARK: - 표시

nonisolated enum CapsuleArt {
    /// 유리병 그림 — 봉인 중엔 씨앗 → 새싹, 열 수 있거나 열었으면 다 자란 싹
    /// (다 자란 병은 알림 목록에 이미 있는 그림을 같이 써요)
    static let seed = "capsule_jar_seed"
    static let sprout = "capsule_jar_sprout"
    static let grown = "notif_capsule_open"
    /// 같은 병의 배경 없는 그림 — 봉인 중 화면 · 알림 아이콘처럼 바탕 위에 병만 올릴 때
    static let seedClear = "capsule_jar_seed_clear"
    static let sproutClear = "capsule_jar_sprout_clear"
    static let grownClear = "capsule_jar_grown_clear"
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

    /// 배경 없는 병 그림 (봉인 중 화면)
    var jarClearImage: String {
        switch status {
        case .unlockable, .opened: CapsuleArt.grownClear
        case .sealed: (waitedFraction() ?? 0.5) < 0.5 ? CapsuleArt.seedClear : CapsuleArt.sproutClear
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

    /// 편지 끝 서명 — 내가 쓴 편지면 "2025년 가을의 나", 받은 편지면 "2025년 가을, 바다정원사"
    static func signature(_ date: Date, from nickname: String? = nil) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        let season = switch parts.month ?? 1 {
        case 3...5: "봄"
        case 6...8: "여름"
        case 9...11: "가을"
        default: "겨울"
        }
        if let nickname { return "\(parts.year ?? 0)년 \(season), \(nickname)" }
        return "\(parts.year ?? 0)년 \(season)의 나"
    }

    /// "300m" · "1km" · "1.5km"
    static func meters(_ value: Double) -> String {
        if value < 1000 { return "\(Int(value.rounded()))m" }
        let km = value / 1000
        return km >= 10 || km.rounded() == km ? "\(Int(km.rounded()))km" : String(format: "%.1fkm", km)
    }
}
