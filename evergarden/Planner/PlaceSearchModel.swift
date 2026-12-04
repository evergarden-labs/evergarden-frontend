//
//  PlaceSearchModel.swift
//  evergarden
//
//  장소 검색 · 일정에 담기 (PLAN-06 검색 · PLAN-02 담기) — 시안 PlaceSearch
//  - 이름으로 찾기(지역·분류로 좁히기) 또는 '이 일정의 여행지' 카드로 그 지역 둘러보기
//  - 결과마다 '+ 추가' / '✓ 담음' — 아래에서 고른 날에 바로 담고, 다시 누르면 그날에서 뺌
//  - 같은 장소를 다른 날에 또 담을 수 있어서 '담음'은 고른 날 기준
//
import Foundation
import Observation

@Observable
final class PlaceSearchModel {
    enum Phase: Equatable {
        /// 검색어 없음 — 최근 검색 · 이 일정의 여행지
        case idle
        case loading
        case loaded
        case failed
    }

    /// 화면이 검색을 다시 할지 판단하는 값 (바뀌면 처음부터 다시 검색)
    struct Query: Equatable {
        var keyword: String
        var regionCode: String?
        var contentTypeId: String?
        var browsing: Bool
    }

    let trip: TripDetail
    var tripId: Int64 { trip.tripId }

    // MARK: 검색 조건

    var keyword = ""
    /// nil이면 전체 지역
    var region: RegionSummary?
    /// nil이면 전체 분류
    var category: String?
    /// 검색어 없이 지역 카드를 눌러 그 지역을 둘러보는 중
    var browsing = false
    /// 담을 날
    var selectedDay: Int

    // MARK: 결과

    private(set) var phase: Phase = .idle
    private(set) var results: [PlaceSummary] = []
    private(set) var totalCount = 0
    private(set) var isLoadingMore = false
    private(set) var error: APIError?
    /// 지역 카드에 보여줄 장소 수 (못 받으면 없음)
    private(set) var regionCounts: [String: Int] = [:]

    // MARK: 담기

    /// 날마다 담긴 장소: dayNumber → (placeId → tripPlaceId)
    private(set) var picked: [Int: [Int64: Int64]]
    /// 지금 담거나 빼는 중인 장소
    private(set) var pending: Set<Int64> = []
    /// 이 화면에서 새로 담은 것 (tripPlaceId)
    private(set) var addedHere: Set<Int64> = []
    /// 담거나 뺀 적이 있으면 일정 상세를 새로 불러야 함
    private(set) var didChange = false
    /// 토스트로 보여줄 한 줄
    var message: String?

    private(set) var recent: [String]

    @ObservationIgnored private var page = 0
    @ObservationIgnored private var hasNext = false
    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let defaults: UserDefaults

    static let recentKey = "eg.placeSearch.recent"
    static let recentLimit = 8

    init(trip: TripDetail, day: Int, client: APIClient = .shared, defaults: UserDefaults = .standard) {
        self.trip = trip
        self.selectedDay = day
        self.client = client
        self.defaults = defaults
        self.recent = defaults.stringArray(forKey: Self.recentKey) ?? []
        // 여행지가 한 곳이면 그 지역으로 좁혀서 시작
        self.region = trip.regions.count == 1 ? trip.regions.first : nil
        var picked: [Int: [Int64: Int64]] = [:]
        for day in trip.days {
            picked[day.dayNumber] = Dictionary(day.places.map { ($0.place.placeId, $0.tripPlaceId) },
                                               uniquingKeysWith: { first, _ in first })
        }
        self.picked = picked
    }

    var query: Query {
        Query(keyword: trimmedKeyword, regionCode: region?.code, contentTypeId: category, browsing: browsing)
    }

    private var trimmedKeyword: String {
        String(keyword.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
    }

    // MARK: - 검색

    /// 조건이 바뀌면 처음부터 검색. 검색어도 둘러보기도 아니면 처음 화면
    func search() async {
        let q = query
        guard !q.keyword.isEmpty || (q.browsing && q.regionCode != nil) else {
            phase = .idle
            results = []
            error = nil
            return
        }
        phase = .loading
        do {
            let first = try await client.page(request(for: q, page: 1))
            guard q == query else { return } // 그사이 조건이 바뀜
            results = first.items
            totalCount = first.meta.totalElements
            page = 1
            hasNext = first.meta.hasNext
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled, q == query else { return }
            error = apiError
            phase = .failed
        } catch {}
    }

    func loadMoreIfNeeded(current place: PlaceSummary) async {
        guard hasNext, !isLoadingMore, phase == .loaded, place.id == results.last?.id else { return }
        let q = query
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.page(request(for: q, page: page + 1))
            guard q == query else { return }
            let known = Set(results.map(\.id))
            results += next.items.filter { !known.contains($0.id) }
            page += 1
            hasNext = next.meta.hasNext
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { message = apiError.userMessage }
        } catch {}
    }

    private func request(for q: Query, page: Int) -> APIRequest<[PlaceSummary], PageMeta> {
        .searchPlaces(keyword: q.keyword.isEmpty ? nil : q.keyword,
                      regionCode: q.regionCode, contentTypeId: q.contentTypeId, page: page)
    }

    /// '이 일정의 여행지' 카드를 눌렀을 때
    func browse(_ region: RegionSummary) {
        keyword = ""
        self.region = region
        browsing = true
    }

    /// 지역을 고르는 메뉴에서 바꿀 때 (전체 지역이면 둘러보기 끝)
    func selectRegion(_ region: RegionSummary?) {
        self.region = region
        if region == nil { browsing = false }
    }

    /// 지역 카드의 장소 수
    func loadRegionCounts() async {
        for region in trip.regions where regionCounts[region.code] == nil {
            if let page = try? await client.page(.searchPlaces(keyword: nil, regionCode: region.code, size: 1)) {
                regionCounts[region.code] = page.meta.totalElements
            }
        }
    }

    // MARK: - 최근 검색

    func rememberKeyword() {
        let word = trimmedKeyword
        guard !word.isEmpty else { return }
        recent.removeAll { $0 == word }
        recent.insert(word, at: 0)
        recent = Array(recent.prefix(Self.recentLimit))
        defaults.set(recent, forKey: Self.recentKey)
    }

    func forget(_ word: String) {
        recent.removeAll { $0 == word }
        defaults.set(recent, forKey: Self.recentKey)
    }

    // MARK: - 담기 · 빼기

    func isPicked(_ placeId: Int64) -> Bool {
        picked[selectedDay]?[placeId] != nil
    }

    /// 고른 날에 담겨 있으면 빼고, 아니면 담음
    func toggle(_ place: PlaceSummary) async {
        if isPicked(place.placeId) {
            await remove(place)
        } else {
            await add(place)
        }
    }

    func add(_ place: PlaceSummary) async {
        let day = selectedDay
        guard !pending.contains(place.placeId) else { return }
        pending.insert(place.placeId)
        defer { pending.remove(place.placeId) }
        do {
            let added = try await client.data(.addTripPlace(tripId: tripId,
                                                            TripPlaceCreateBody(placeId: place.placeId, dayNumber: day)))
            picked[day, default: [:]][place.placeId] = added.tripPlaceId
            addedHere.insert(added.tripPlaceId)
            didChange = true
            rememberKeyword()
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { message = apiError.userMessage }
        } catch {}
    }

    func remove(_ place: PlaceSummary) async {
        let day = selectedDay
        guard let tripPlaceId = picked[day]?[place.placeId], !pending.contains(place.placeId) else { return }
        pending.insert(place.placeId)
        defer { pending.remove(place.placeId) }
        do {
            try await client.execute(.removeTripPlace(tripId: tripId, tripPlaceId: tripPlaceId))
            picked[day]?[place.placeId] = nil
            addedHere.remove(tripPlaceId)
            didChange = true
        } catch let apiError as APIError {
            // 이미 빠져 있으면 빠진 것으로 맞춤
            if apiError.code == .tripPlaceNotFound {
                picked[day]?[place.placeId] = nil
                addedHere.remove(tripPlaceId)
                didChange = true
            } else if apiError.kind != .cancelled {
                message = apiError.userMessage
            }
        } catch {}
    }
}
