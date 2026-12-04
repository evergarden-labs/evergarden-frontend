//
//  PlannerAPI.swift
//  evergarden
//
//  플래너 요청 정의 (evergardenapi.yaml 플래너 태그 · PLAN-01 ~ PLAN-11)
//  공유 코스 가져오기(PLAN-12, /posts/{postId}/course/import)는 커뮤니티 단계에서 추가합니다.
//
//  사용 예:
//    let page = try await APIClient.shared.page(.trips(page: 1))
//    let trip = try await APIClient.shared.data(.trip(id: 12))
//    try await APIClient.shared.execute(.deleteTrip(id: 12))
//
import Foundation

// MARK: - 일정

nonisolated extension APIRequest where Payload == [TripSummary], Meta == PageMeta {
    /// 일정 목록 (PLAN-11). 다가오는·진행 중 여행이 먼저(시작일 순), 지난 여행은 뒤(최근 순) — ADR-040
    static func trips(page: Int, size: Int = PageSize.default) -> Self {
        .get("/trips", query: .page(page, size: size))
    }
}

nonisolated extension APIRequest where Payload == TripDetail, Meta == EmptyMeta {
    /// 일정 생성 (PLAN-01). 400 INVALID_DATE_RANGE · 404 REGION_NOT_FOUND
    static func createTrip(_ body: TripCreateBody) -> Self {
        .post("/trips", body: body)
    }

    /// 일정 상세 (PLAN-03). 403 NOT_RESOURCE_OWNER · 404 TRIP_NOT_FOUND
    static func trip(id: Int64) -> Self {
        .get("/trips/\(id)")
    }

    /// 일정 정보 수정 (PLAN-04).
    /// 기간을 줄여서 사라질 날에 장소가 있으면 409 TRIP_DAYS_HAVE_PLACES (details.displacedDays — ADR-041)
    static func updateTrip(id: Int64, _ body: TripUpdateBody) -> Self {
        .patch("/trips/\(id)", body: body)
    }

    /// 방문 순서 변경 (PLAN-02 · PLAN-04). 담긴 장소를 **모두** 보내야 함
    static func reorderTripPlaces(tripId: Int64, _ body: TripPlaceOrderBody) -> Self {
        .put("/trips/\(tripId)/places/order", body: body)
    }

    /// AI 배치 적용 (PLAN-09). 제안 결과 items를 그대로 보냄
    static func applyAutoArrange(tripId: Int64, items: [AutoArrangeItem]) -> Self {
        .post("/trips/\(tripId)/auto-arrange/apply", body: AutoArrangeApplyBody(items: items))
    }
}

nonisolated extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
    /// 일정 삭제 (PLAN-05). 연결된 아카이브는 남음 (ADR-001)
    static func deleteTrip(id: Int64) -> Self {
        .delete("/trips/\(id)")
    }

    /// 담긴 장소 빼기 (PLAN-04)
    static func removeTripPlace(tripId: Int64, tripPlaceId: Int64) -> Self {
        .delete("/trips/\(tripId)/places/\(tripPlaceId)")
    }
}

// MARK: - 일정에 담긴 장소

nonisolated extension APIRequest where Payload == TripPlace, Meta == EmptyMeta {
    /// 일정에 장소 담기 (PLAN-02 · PLAN-08). dayNumber가 기간 밖이면 400
    static func addTripPlace(tripId: Int64, _ body: TripPlaceCreateBody) -> Self {
        .post("/trips/\(tripId)/places", body: body)
    }

    /// 담긴 장소 수정 — 날짜·순서 옮기기, 메모 (PLAN-04)
    static func updateTripPlace(tripId: Int64, tripPlaceId: Int64, _ body: TripPlaceUpdateBody) -> Self {
        .patch("/trips/\(tripId)/places/\(tripPlaceId)", body: body)
    }
}

// MARK: - 추천 · 자동 배치 · 지도

nonisolated extension APIRequest where Payload == [PlaceSummary], Meta == PageMeta {
    /// 주변 추천 (PLAN-08). 그날 담긴 장소들 반경 5km, 이미 담은 곳 제외 (ADR-042)
    static func nearbyPlaces(tripId: Int64, dayNumber: Int, page: Int = 1, size: Int = PageSize.default) -> Self {
        .get("/trips/\(tripId)/nearby-places",
             query: [URLQueryItem(name: "dayNumber", value: String(dayNumber))] + .page(page, size: size))
    }

    /// 장소 검색 (PLAN-06). 관광공사 장애면 503 TOUR_API_UNAVAILABLE
    /// - Parameters:
    ///   - keyword: 장소명 부분 일치 (1~50자)
    ///   - regionCode: 시/도를 주면 하위 시군구까지 포함
    ///   - contentTypeId: 관광지·음식점·숙박 등 분류
    static func searchPlaces(keyword: String?, regionCode: String? = nil, contentTypeId: String? = nil,
                             page: Int = 1, size: Int = PageSize.default) -> Self {
        .get("/places/search",
             query: .optional([("keyword", keyword), ("regionCode", regionCode), ("contentTypeId", contentTypeId)])
                + .page(page, size: size))
    }
}

nonisolated extension APIRequest where Payload == AutoArrangeResult, Meta == EmptyMeta {
    /// AI 순서 정리 미리보기 (PLAN-09). **저장하지 않음** — ADR-031
    static func autoArrange(tripId: Int64, additionalPlaceIds: [Int64]? = nil) -> Self {
        .post("/trips/\(tripId)/auto-arrange", body: AutoArrangeBody(additionalPlaceIds: additionalPlaceIds))
    }
}

nonisolated extension APIRequest where Payload == TripRoute, Meta == EmptyMeta {
    /// 코스 지도 데이터 (PLAN-10). 거리는 직선 거리 (ADR-043)
    static func tripRoute(tripId: Int64) -> Self {
        .get("/trips/\(tripId)/route")
    }
}

nonisolated extension APIRequest where Payload == PlaceDetail, Meta == EmptyMeta {
    /// 장소 상세 (PLAN-07). 처음 조회할 때 서버가 관광공사에서 받아 저장 (ADR-061)
    static func place(id: Int64) -> Self {
        .get("/places/\(id)")
    }
}

// MARK: - 기간을 줄일 때 (409 TRIP_DAYS_HAVE_PLACES의 details)

/// 사라질 날에 담긴 장소 수 (ADR-041). 화면에서 "3일차에 장소 2곳이 있어요"처럼 안내
nonisolated struct DisplacedDays: Decodable, Sendable {
    struct Day: Decodable, Sendable {
        let dayNumber: Int
        let placeCount: Int
    }
    let displacedDays: [Day]
}
