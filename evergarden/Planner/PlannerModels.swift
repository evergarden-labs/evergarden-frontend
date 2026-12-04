//
//  PlannerModels.swift
//  evergarden
//
//  플래너(여행 일정) 모델 — evergardenapi.yaml '여행 일정(코스)' · '지역 · 장소' 스키마
//  필드 이름은 백엔드 DTO(trip/dto, place/dto)와 같습니다.
//
import Foundation

// MARK: - 지역 · 장소

/// 시/도 또는 시군구 (콘텐츠랩 코드 그대로 — ADR-004)
nonisolated struct RegionSummary: Codable, Hashable, Sendable, Identifiable {
    enum Level: String, Codable, Sendable {
        case sido = "SIDO"
        case sigungu = "SIGUNGU"
    }

    /// 예) "11"(서울특별시), "11110"(종로구)
    let code: String
    let name: String
    let level: Level

    var id: String { code }
}

/// 장소 요약 (검색 결과, 일정에 담긴 장소)
nonisolated struct PlaceSummary: Codable, Hashable, Sendable, Identifiable {
    let placeId: Int64
    /// 콘텐츠랩 contentid
    let contentId: String?
    /// 관광지·음식점·숙박 등 분류 코드
    let contentTypeId: String?
    let title: String
    let thumbnailUrl: URL?
    let lat: Double
    let lng: Double
    let region: RegionSummary

    var id: Int64 { placeId }
}

/// 장소 상세 (PLAN-07). 이용 시간·휴무일은 콘텐츠랩 원문 그대로 (ADR-049)
nonisolated struct PlaceDetail: Decodable, Hashable, Sendable, Identifiable {
    let placeId: Int64
    let contentId: String?
    let contentTypeId: String?
    let title: String
    let thumbnailUrl: URL?
    let lat: Double
    let lng: Double
    let region: RegionSummary
    let addr: String?
    let tel: String?
    let overview: String?
    let useTime: String?
    let restDate: String?
    let imageUrls: [URL]

    var id: Int64 { placeId }

    var summary: PlaceSummary {
        PlaceSummary(placeId: placeId, contentId: contentId, contentTypeId: contentTypeId, title: title,
                     thumbnailUrl: thumbnailUrl, lat: lat, lng: lng, region: region)
    }
}

// MARK: - 일정

/// 오늘과 여행 기간을 비교해 서버가 계산
nonisolated enum TripStatus: String, Codable, Sendable {
    case upcoming = "UPCOMING"
    case ongoing = "ONGOING"
    case past = "PAST"
}

/// 일정 목록 한 줄 (PLAN-11)
nonisolated struct TripSummary: Decodable, Hashable, Sendable, Identifiable {
    let tripId: Int64
    let title: String
    let startDate: DateOnly
    let endDate: DateOnly
    let status: TripStatus
    let regions: [RegionSummary]
    /// 담긴 장소 수
    let placeCount: Int
    /// 담긴 장소 중 첫 번째의 대표 이미지
    let thumbnailUrl: URL?
    /// 연결된 아카이브 (ADR-001)
    let linkedArchiveId: Int64?

    var id: Int64 { tripId }
}

/// 일정 상세 (PLAN-03). `days`에는 장소가 없는 날도 모두 들어 있음
nonisolated struct TripDetail: Decodable, Hashable, Sendable, Identifiable {
    let tripId: Int64
    let title: String
    let startDate: DateOnly
    let endDate: DateOnly
    let status: TripStatus
    let regions: [RegionSummary]
    let placeCount: Int
    let thumbnailUrl: URL?
    let linkedArchiveId: Int64?
    let days: [TripDay]
    /// 남의 코스를 가져와 만든 일정이면 원본 (ADR-005)
    let originTripId: Int64?

    var id: Int64 { tripId }

    /// 담긴 장소 전체 (일자 → 방문 순서)
    var allPlaces: [TripPlace] { days.flatMap(\.places) }
}

/// 하루치 일정. `places`는 방문 순서(sortOrder) 오름차순
nonisolated struct TripDay: Decodable, Hashable, Sendable, Identifiable {
    /// 여행 1일차 = 1
    let dayNumber: Int
    let date: DateOnly
    let places: [TripPlace]

    var id: Int { dayNumber }
}

/// 일정에 담긴 장소 한 건. 같은 장소를 다른 날 또 담으면 tripPlaceId가 다름
nonisolated struct TripPlace: Decodable, Hashable, Sendable, Identifiable {
    let tripPlaceId: Int64
    let place: PlaceSummary
    let dayNumber: Int
    /// 그 날의 방문 순서 (1부터)
    let sortOrder: Int
    let memo: String?

    var id: Int64 { tripPlaceId }
}

// MARK: - 요청 본문

/// POST /trips (PLAN-01)
nonisolated struct TripCreateBody: Encodable, Sendable {
    /// 1~60자
    let title: String
    let startDate: DateOnly
    let endDate: DateOnly
    /// 여행지 1곳 이상 (시/도 또는 시군구 코드)
    let regionCodes: [String]
}

/// PATCH /trips/{tripId} (PLAN-04). nil인 필드는 보내지 않아 변경하지 않음
nonisolated struct TripUpdateBody: Encodable, Sendable {
    var title: String?
    var startDate: DateOnly?
    var endDate: DateOnly?
    var regionCodes: [String]?

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encodeIfPresent(startDate, forKey: .startDate)
        try container.encodeIfPresent(endDate, forKey: .endDate)
        try container.encodeIfPresent(regionCodes, forKey: .regionCodes)
    }

    private enum CodingKeys: String, CodingKey { case title, startDate, endDate, regionCodes }
}

/// POST /trips/{tripId}/places (PLAN-02 · PLAN-08). sortOrder를 빼면 그날 맨 뒤에 붙음
nonisolated struct TripPlaceCreateBody: Encodable, Sendable {
    let placeId: Int64
    let dayNumber: Int
    var sortOrder: Int? = nil
    /// 500자까지
    var memo: String? = nil
}

/// PATCH /trips/{tripId}/places/{tripPlaceId}. nil인 필드는 보내지 않음
/// memo를 지우려면 `clearMemo = true`
nonisolated struct TripPlaceUpdateBody: Encodable, Sendable {
    var dayNumber: Int?
    var sortOrder: Int?
    var memo: String?
    /// memo를 null로 보내서 지움
    var clearMemo = false

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(dayNumber, forKey: .dayNumber)
        try container.encodeIfPresent(sortOrder, forKey: .sortOrder)
        if clearMemo {
            try container.encodeNil(forKey: .memo)
        } else {
            try container.encodeIfPresent(memo, forKey: .memo)
        }
    }

    private enum CodingKeys: String, CodingKey { case dayNumber, sortOrder, memo }
}

/// PUT /trips/{tripId}/places/order — 일정에 담긴 **모든** 장소를 보내야 함 (부분 전송 거부)
nonisolated struct TripPlaceOrderBody: Encodable, Sendable {
    struct Item: Encodable, Sendable {
        let tripPlaceId: Int64
        let dayNumber: Int
        let sortOrder: Int
    }
    let items: [Item]
}

// MARK: - AI 순서 정리 (PLAN-09)

/// POST /trips/{tripId}/auto-arrange 본문. 비우면 담긴 장소만 재배치
nonisolated struct AutoArrangeBody: Encodable, Sendable {
    /// 아직 일정에 없지만 함께 넣어보고 싶은 장소 (어느 날에 넣을지는 서버가 고름)
    var additionalPlaceIds: [Int64]? = nil

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(additionalPlaceIds, forKey: .additionalPlaceIds)
    }

    private enum CodingKeys: String, CodingKey { case additionalPlaceIds }
}

/// 제안된 자리 하나. tripPlaceId가 nil이면 새로 추가될 장소 (ADR-060)
nonisolated struct AutoArrangeItem: Codable, Hashable, Sendable {
    let tripPlaceId: Int64?
    let dayNumber: Int
    let sortOrder: Int
    let place: PlaceSummary
}

/// 제안 결과. **저장되지 않음** — 그대로 apply에 보내면 적용
nonisolated struct AutoArrangeResult: Decodable, Hashable, Sendable {
    let items: [AutoArrangeItem]
    /// 지금 순서대로 다녔을 때 이동 거리 합 (직선, 미터)
    let currentDistanceMeters: Int
    /// 제안한 순서의 이동 거리 합 (추가 장소 포함)
    let proposedDistanceMeters: Int
}

/// POST /trips/{tripId}/auto-arrange/apply 본문 — 제안 결과의 items 그대로
nonisolated struct AutoArrangeApplyBody: Encodable, Sendable {
    let items: [AutoArrangeItem]
}

// MARK: - 코스 지도 (PLAN-10)

nonisolated struct TripRoute: Decodable, Hashable, Sendable {
    struct Day: Decodable, Hashable, Sendable, Identifiable {
        let dayNumber: Int
        /// 방문 순서대로
        let points: [Point]
        /// 그날 이동 거리 합 — 직선 거리라 실제보다 짧음 (ADR-043)
        let totalDistanceMeters: Int?

        var id: Int { dayNumber }
    }

    struct Point: Decodable, Hashable, Sendable {
        let sortOrder: Int
        let tripPlaceId: Int64?
        let lat: Double
        let lng: Double
        let title: String
    }

    /// 지도를 여기에 맞추면 동선 전체가 보임. 장소가 없으면 nil
    struct BoundingBox: Decodable, Hashable, Sendable {
        let minLat: Double
        let minLng: Double
        let maxLat: Double
        let maxLng: Double
    }

    let tripId: Int64
    let days: [Day]
    let boundingBox: BoundingBox?
}

// MARK: - 빈 링크 받아 주기

/// 관광공사 자료는 사진이 없으면 `"thumbnailUrl": ""`처럼 빈 글자로 옴.
/// 기본 디코딩은 이걸 오류로 보고 목록 전체를 버리므로, 빈 글자나 잘못된 링크는 '없음'으로 받음
/// (자동 생성되는 Decodable 코드가 `URL?` · `[URL]`을 읽을 때 이 함수들을 씀)
nonisolated extension KeyedDecodingContainer {
    func decodeIfPresent(_ type: URL.Type, forKey key: Key) throws -> URL? {
        guard let text = try decodeIfPresent(String.self, forKey: key)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return URL(string: text)
    }

    func decode(_ type: [URL].Type, forKey key: Key) throws -> [URL] {
        try decode([String].self, forKey: key).compactMap { text in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : URL(string: trimmed)
        }
    }
}
