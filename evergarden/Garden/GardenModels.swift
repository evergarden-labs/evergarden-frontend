//
//  GardenModels.swift
//  evergarden
//
//  정원 · 도감 모델 · 요청 (evergardenapi.yaml '정원' 태그 · GARDEN-01)
//  필드 이름은 백엔드 DTO(garden/dto)와 같습니다.
//
//  그림은 서버가 아니라 앱에 들어 있어요(ADR-067) — `GardenArt`가 식물 이름으로 찾아요.
//  1단계는 모든 지역 공통 새싹, 2 · 3단계는 지역별 그림(Assets › Garden › plant_*)
//
import Foundation

nonisolated enum GardenObjectType: String, Decodable, Sendable {
    case plant = "PLANT"
    case object = "OBJECT"
}

/// 도감 정보 (사용자가 가졌는지와 무관한 마스터 데이터)
nonisolated struct GardenObject: Decodable, Hashable, Sendable, Identifiable {
    /// 환경마다 달라지는 자동증가값이라 그림 매핑에 쓰지 않아요(ADR-067)
    let gardenObjectId: Int64
    /// 유니크. 이 이름으로 앱 내장 그림을 찾아요
    let name: String
    let type: GardenObjectType
    let maxStage: Int
    /// 지역 전용이면 그 시/도, 공통이면 nil
    let region: RegionSummary?

    var id: Int64 { gardenObjectId }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.gardenObjectId == rhs.gardenObjectId }
    func hash(into hasher: inout Hasher) { hasher.combine(gardenObjectId) }
}

/// 내 정원에 심긴 식물 하나
nonisolated struct UserGardenObject: Decodable, Hashable, Sendable, Identifiable {
    let userGardenObjectId: Int64
    let gardenObject: GardenObject
    /// 현재 성장 단계 (1부터)
    let stage: Int
    /// 지금은 늘 nil — 해금 순서대로 정해진 자리에 자동 배치해요(ADR-066)
    let positionX: Int?
    let positionY: Int?
    let unlockedAt: Date
    let lastGrownAt: Date?

    var id: Int64 { userGardenObjectId }
    var isFullyGrown: Bool { stage >= gardenObject.maxStage }
}

nonisolated struct Garden: Decodable, Sendable {
    /// 해금한 순서(오래된 순). 이 순서대로 1번 자리부터 채워요
    let objects: [UserGardenObject]
    let unlockedCount: Int
    let totalCount: Int
}

nonisolated extension APIRequest where Payload == Garden, Meta == EmptyMeta {
    /// 내 정원 (GARDEN-01). 해금한 것만 와요
    static func garden() -> Self { .get("/garden") }
}

nonisolated extension APIRequest where Payload == [GardenObject], Meta == EmptyMeta {
    /// 도감 전체 (GARDEN-01). 해금 여부와 무관한 마스터 데이터 — `garden()`과 id로 합쳐요
    static func gardenObjects() -> Self { .get("/garden-objects") }
}

// MARK: - 성장 일정

nonisolated extension UserGardenObject {
    /// 같은 식물은 7일에 한 번만 자라요 — 마지막 성장(없으면 해금)부터 셉니다
    static let cooldownDays = 7

    /// 다음에 자랄 수 있는 날. 다 자랐으면 nil
    var nextGrowableAt: Date? {
        guard !isFullyGrown else { return nil }
        return Calendar.current.date(byAdding: .day, value: Self.cooldownDays, to: lastGrownAt ?? unlockedAt)
    }
}

// MARK: - 그림

/// 식물 이름 → 앱 내장 그림 (디자인 캔버스 'GardenPlantAssets' · ADR-067)
nonisolated enum GardenArt {
    /// 그림이 그려진 단계까지 (1 공통 새싹 · 2 · 3)
    static let drawnStages = 3

    /// 서버 이름(`garden_objects.name`) → 그림 키. 백엔드 seed-garden-objects.sql과 같은 이름이에요
    private static let keys: [String: String] = [
        "찔레 덤불": "jjille", "해당화": "haedang", "금빛 이삭": "isak", "주목": "yew",
        "잎새풀": "ipsae", "방울토마토": "tomato", "루핀": "lupine", "꽈리": "kkwari",
        "백일홍": "zinnia", "팬지": "pansy", "튤립": "tulip", "금잔화": "marigold",
        "붉은 튤립": "redtulip", "양배추": "cabbage", "수레국화": "cornflower", "동백꽃": "dongbaek",
    ]

    /// 단계별 그림 이름. 1단계 · 모르는 이름은 공통 새싹
    static func imageName(for name: String, stage: Int) -> String {
        let stage = min(max(stage, 1), drawnStages)
        guard stage > 1, let key = keys[name] else { return "plant_sprout_1" }
        return "plant_\(key)_\(stage)"
    }
}
