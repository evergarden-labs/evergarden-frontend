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
