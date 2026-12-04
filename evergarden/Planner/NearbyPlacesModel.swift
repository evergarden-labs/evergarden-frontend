//
//  NearbyPlacesModel.swift
//  evergarden
//
//  주변 5km 추천 (PLAN-08) — 시안 NearbyPlaces
//  - 그날 담긴 장소들 각각의 반경 5km 안, 이미 일정에 있는 곳은 빼고, 가까운 순 (서버 ADR-042)
//  - 여러 곳을 골라 한 번에 그날 끝에 담음. 순서는 일정에서 바꾸거나 AI 순서 정리로
//  - 분류 칩은 서버에 조건이 없어 받은 목록에서 거름 — 고른 분류가 적게 보이면 다음 쪽을 더 받아 채움
//
import Foundation
import Observation

@Observable
final class NearbyPlacesModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    let tripId: Int64
    let day: TripDay
    var stops: [PlaceSummary] { day.places.map(\.place) }

    private(set) var phase: Phase = .loading
    private(set) var items: [PlaceSummary] = []
    private(set) var totalCount = 0
    private(set) var isLoadingMore = false
    private(set) var error: APIError?

    /// nil이면 전체
    var category: String? {
        didSet { if category != oldValue { Task { await fillIfNeeded() } } }
    }

    /// 고른 장소 (고른 순서대로)
    private(set) var selected: [PlaceSummary] = []
    private(set) var isAdding = false
    /// 토스트로 보여줄 한 줄
    var message: String?

    @ObservationIgnored private var page = 0
    @ObservationIgnored private var hasNext = false
    @ObservationIgnored private let client: APIClient

    /// 분류로 거른 목록이 이보다 적으면 다음 쪽을 더 받음
    static let fillTarget = 15

    init(tripId: Int64, day: TripDay, client: APIClient = .shared) {
        self.tripId = tripId
        self.day = day
        self.client = client
    }

    // MARK: - 화면에 쓰는 값

    var visible: [PlaceSummary] {
        guard let category else { return items }
        return items.filter { $0.contentTypeId == category }
    }

    /// 가장 가까운 그날 장소 (번호는 1부터)
    func nearestStop(to place: PlaceSummary) -> (number: Int, title: String, meters: Double)? {
        stops.enumerated()
            .map { (number: $0.offset + 1, title: $0.element.title, meters: GeoDistance.meters($0.element, place)) }
            .min { $0.meters < $1.meters }
    }

    func isSelected(_ place: PlaceSummary) -> Bool {
        selected.contains { $0.placeId == place.placeId }
    }

    func toggle(_ place: PlaceSummary) {
        if let index = selected.firstIndex(where: { $0.placeId == place.placeId }) {
            selected.remove(at: index)
        } else {
            selected.append(place)
        }
    }

    // MARK: - 불러오기

    func load() async {
        phase = .loading
        error = nil
        do {
            let first = try await client.page(.nearbyPlaces(tripId: tripId, dayNumber: day.dayNumber, page: 1, size: PageSize.max))
            items = first.items
            totalCount = first.meta.totalElements
            page = 1
            hasNext = first.meta.hasNext
            phase = .loaded
            await fillIfNeeded()
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            error = apiError
            phase = .failed
        } catch {}
    }

    /// 목록 끝에 닿았을 때
    func loadMoreIfNeeded(current place: PlaceSummary) async {
        guard place.id == visible.last?.id else { return }
        await loadNextPage()
    }

    /// 고른 분류가 적게 보이면 더 받아 채움
    private func fillIfNeeded() async {
        while phase == .loaded, hasNext, visible.count < Self.fillTarget {
            guard await loadNextPage() else { return }
        }
    }

    @discardableResult
    private func loadNextPage() async -> Bool {
        guard hasNext, !isLoadingMore, phase == .loaded else { return false }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.page(.nearbyPlaces(tripId: tripId, dayNumber: day.dayNumber,
                                                           page: page + 1, size: PageSize.max))
            let known = Set(items.map(\.id))
            items += next.items.filter { !known.contains($0.id) }
            page += 1
            hasNext = next.meta.hasNext
            return true
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { message = apiError.userMessage }
            return false
        } catch {
            return false
        }
    }

    // MARK: - 담기

    /// 고른 장소를 그날 끝에 고른 순서대로 담음. 담은 수를 돌려줌 (중간에 실패하면 거기까지)
    func addSelected() async -> Int {
        guard !isAdding, !selected.isEmpty else { return 0 }
        isAdding = true
        defer { isAdding = false }
        var added = 0
        for place in selected {
            do {
                _ = try await client.data(.addTripPlace(tripId: tripId,
                                                        TripPlaceCreateBody(placeId: place.placeId, dayNumber: day.dayNumber)))
                added += 1
            } catch let apiError as APIError {
                if apiError.kind != .cancelled {
                    message = added == 0
                        ? "담지 못했어요. \(apiError.userMessage)"
                        : "\(added)곳만 담았어요. \(apiError.userMessage)"
                }
                break
            } catch {
                break
            }
        }
        // 담은 곳은 이제 일정에 있으니 추천에서 뺌
        let addedIds = Set(selected.prefix(added).map(\.placeId))
        items.removeAll { addedIds.contains($0.placeId) }
        selected.removeAll { addedIds.contains($0.placeId) }
        return added
    }
}
