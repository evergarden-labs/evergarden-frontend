//
//  RegionVisitModels.swift
//  evergarden
//
//  지역 방문 인증 모델 · 요청 (evergardenapi.yaml '지도 · 지역 인증' 태그 · MAP-01 · 02 · 03 · GARDEN-02)
//  필드 이름은 백엔드 DTO(map/dto)와 같습니다.
//
import Foundation

/// 인증 한 번이 정원에 남긴 결과 (ADR-018 · 038)
nonisolated enum RewardStatus: String, Decodable, Sendable {
    /// 그 지역 식물을 처음 심었어요
    case unlocked = "UNLOCKED"
    /// 한 단계 자랐어요
    case grown = "GROWN"
    /// 7일 안에 이미 자랐거나 다 자라서 이번엔 그대로예요 (인증 기록은 남아요)
    case cooldown = "COOLDOWN"
    /// 그 지역에 지정된 식물이 없어요
    case none = "NONE"
}

/// 지도 색칠용 — 안 간 지역도 `visited = false`로 와요. 시/도로 물으면 그 안 시군구 방문까지 더해요
nonisolated struct RegionVisitStatus: Decodable, Sendable, Identifiable {
    let region: RegionSummary
    let visited: Bool
    let visitCount: Int
    let lastVisitedAt: Date?

    var id: String { region.code }
}

nonisolated struct VisitReward: Decodable, Sendable {
    let visitId: Int64
    let region: RegionSummary
    let rewardStatus: RewardStatus
    let gardenObject: GardenObject?
    /// 자랐을 때만
    let previousStage: Int?
    let currentStage: Int?
    /// 쿨다운일 때 다시 자랄 수 있는 때. 다 자랐으면 nil
    let nextAvailableAt: Date?
}

nonisolated struct RegionVisitResult: Decodable, Sendable {
    let visitId: Int64
    /// 좌표로 판정된 지역 (대개 시군구)
    let region: RegionSummary
    let verifiedAt: Date
    let isFirstVisit: Bool
    let rewardStatus: RewardStatus
    /// `rewardStatus == .none`이면 nil
    let reward: VisitReward?
}

/// 지역 상세 (MAP-03) — 지도에서 지역을 골랐을 때
nonisolated struct RegionDetail: Decodable, Sendable {
    let code: String
    let name: String
    let level: RegionSummary.Level
    let centerLat: Double?
    let centerLng: Double?
    let visited: Bool
    let visitCount: Int
    /// 이 지역에서 얻을 수 있는 식물. 지역당 하나라 0개 또는 1개예요 (ADR-065)
    let availableGardenObjects: [GardenObject]

    var summary: RegionSummary { RegionSummary(code: code, name: name, level: level) }
    var plant: GardenObject? { availableGardenObjects.first }
}

nonisolated struct RegionVisitBody: Encodable, Sendable {
    let lat: Double
    let lng: Double
    let accuracyMeters: Double
    /// 보내면 서버가 판정한 지역 코드와 정확히 같은지 봐요. 판정은 대개 시군구라
    /// 시/도 칸을 고른 지도에서는 보내지 않고, 돌아온 지역으로 앱이 맞춰요
    let regionCode: String?
}

nonisolated extension APIRequest where Payload == [RegionVisitStatus], Meta == EmptyMeta {
    /// 내 지역 방문 현황 (MAP-02). 지도는 시/도 단위
    static func myRegions(level: RegionSummary.Level = .sido) -> Self {
        .get("/users/me/regions", query: [URLQueryItem(name: "level", value: level.rawValue)])
    }
}

nonisolated extension APIRequest where Payload == RegionVisitResult, Meta == EmptyMeta {
    /// 지역 인증 (MAP-01). 정확도 100m 초과 · 판정 실패 · 관광공사 장애는 오류로 와요
    static func verifyRegionVisit(_ body: RegionVisitBody) -> Self {
        .post("/region-visits", body: body)
    }
}

nonisolated extension APIRequest where Payload == RegionDetail, Meta == EmptyMeta {
    /// 지역 상세 (MAP-03). 관광지 목록은 `regionPlaces`로 따로 받아요
    static func region(code: String) -> Self { .get("/regions/\(code)") }
}

nonisolated extension APIRequest where Payload == [PlaceSummary], Meta == PageMeta {
    /// 지역의 장소 (MAP-03). 시/도 코드면 그 안 시군구 장소까지
    static func regionPlaces(code: String, contentTypeId: String? = nil, page: Int = 1, size: Int = PageSize.default) -> Self {
        var query: [URLQueryItem] = .page(page, size: size)
        if let contentTypeId { query.append(URLQueryItem(name: "contentTypeId", value: contentTypeId)) }
        return .get("/regions/\(code)/places", query: query)
    }
}
