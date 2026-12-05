//
//  RegionDetailModel.swift
//  evergarden
//
//  지역 상세 상태 (MAP-03)
//  - 지역 상세(GET /regions/{code})와 내 정원(GET /garden)을 같이 받아
//    이 지역 식물을 가졌는지 · 몇 단계인지 알아요. 정원을 못 받으면 식물은 '모름'으로 두고 넘어가요
//  - 장소는 분류(관광지 · 음식점 …)별로 GET /regions/{code}/places, 아래로 내리면 다음 쪽
//
import Foundation
import Observation

@Observable
final class RegionDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    let region: RegionSummary
    /// 지도에서 넘겨받은 마지막 인증일 (상세 응답에는 없어요)
    let lastVisitedAt: Date?

    private(set) var phase: Phase = .loading
    private(set) var detail: RegionDetail?
    private(set) var error: APIError?
    /// 이 지역 식물을 내 정원에서 찾은 것. nil이면 아직 못 얻었거나 정원을 못 받았어요
    private(set) var owned: UserGardenObject?
    /// 정원을 받았는지 — 못 받았으면 '아직 못 얻었어요'라고 단정하지 않아요
    private(set) var gardenKnown = false

    // 장소
    /// 고른 분류 (nil = 전체). 처음엔 관광지 — 전체는 이름순이라 숫자로 시작하는 가게가 먼저 나와요
    private(set) var category: String? = "12"
    private(set) var places: [PlaceSummary] = []
    private(set) var placesPhase: Phase = .loading
    private(set) var placesError: APIError?
    private(set) var totalCount = 0
    private(set) var isLoadingMore = false
    @ObservationIgnored private var page = 1
    @ObservationIgnored private var hasNext = false

    @ObservationIgnored private let client: APIClient

    static let pageSize = 20

    init(region: RegionSummary, lastVisitedAt: Date? = nil, client: APIClient = .shared) {
        self.region = region
        self.lastVisitedAt = lastVisitedAt
        self.client = client
    }

    var plant: GardenObject? { detail?.plant }

    // MARK: - 지역

    func load() async {
        if detail == nil { phase = .loading }
        async let places: Void = loadPlaces()
        do {
            async let garden = try? client.data(.garden())
            let detail = try await client.data(.region(code: region.code))
            let mine = await garden
            self.detail = detail
            gardenKnown = mine != nil
            owned = detail.plant.flatMap { plant in
                mine?.objects.first { $0.gardenObject.gardenObjectId == plant.gardenObjectId }
            }
            error = nil
            phase = .loaded
        } catch let error as APIError {
            if error.kind != .cancelled, detail == nil {
                self.error = error
                phase = .failed
            }
        } catch {}
        await places
    }

    // MARK: - 장소

    func selectCategory(_ contentTypeId: String?) {
        guard contentTypeId != category else { return }
        category = contentTypeId
        Task { await loadPlaces() }
    }

    func loadPlaces() async {
        let wanted = category
        placesPhase = .loading
        places = []
        do {
            let first = try await client.page(.regionPlaces(code: region.code, contentTypeId: wanted, page: 1, size: Self.pageSize))
            // 그새 분류를 바꿨으면 버려요
            guard wanted == category else { return }
            places = first.items
            totalCount = first.meta.totalElements
            page = 1
            hasNext = first.meta.hasNext
            placesError = nil
            placesPhase = .loaded
        } catch let error as APIError {
            guard wanted == category, error.kind != .cancelled else { return }
            placesError = error
            placesPhase = .failed
        } catch {}
    }

    func loadMoreIfNeeded(current place: PlaceSummary) async {
        guard hasNext, !isLoadingMore, placesPhase == .loaded, place.id == places.last?.id else { return }
        let wanted = category
        isLoadingMore = true
        defer { isLoadingMore = false }
        guard let next = try? await client.page(.regionPlaces(code: region.code, contentTypeId: wanted,
                                                              page: page + 1, size: Self.pageSize)),
              wanted == category else { return }
        let known = Set(places.map(\.id))
        places += next.items.filter { !known.contains($0.id) }
        page += 1
        hasNext = next.meta.hasNext
    }
}
