//
//  AddToTripModel.swift
//  evergarden
//
//  장소 하나를 내 일정에 담기 (MAP-03 · PLAN-02) — 지도 · 지역 상세 · 장소 상세에서
//  - 다가오는 · 진행 중 여행만 골라요(지난 여행은 빼요). 이 장소 지역을 지나는 여행이 위로
//  - 여행을 고르면 그 일정 상세를 받아 날짜 칸을 보여 줘요. 이미 그날 담긴 장소면 '담음'
//  - 처음 고르는 날: 여행 중이면 오늘, 아니면 1일차
//  - 담으면 POST /trips/{id}/places, 플래너 목록에 알려요(egTripsChanged)
//  - 마지막으로 담은 여행을 기억해 다음에 먼저 골라 둬요 (앱을 켜 둔 동안만)
//
import Foundation
import Observation

@Observable
final class AddToTripModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    let place: PlaceSummary

    private(set) var phase: Phase = .loading
    private(set) var trips: [TripSummary] = []
    private(set) var error: APIError?

    private(set) var selectedTripId: Int64?
    /// 고른 여행의 날짜들 (받는 중이면 nil)
    private(set) var detail: TripDetail?
    private(set) var loadingDetail = false
    var selectedDay: Int?

    private(set) var isSaving = false
    /// 담기 실패 등 잠깐 보여 줄 말
    var message: String?

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private static var lastTripId: Int64?

    init(place: PlaceSummary, client: APIClient = .shared) {
        self.place = place
        self.client = client
    }

    // MARK: - 읽기

    /// 이 장소 지역을 지나는 여행인지 — 시군구 코드는 시/도 코드로 시작해요(ADR-004)
    func passesHere(_ trip: TripSummary) -> Bool {
        trip.regions.contains { place.region.code.hasPrefix($0.code) || $0.code.hasPrefix(place.region.code) }
    }

    var selectedTrip: TripSummary? { trips.first { $0.tripId == selectedTripId } }

    /// 이 장소가 이미 담긴 날
    func alreadyIn(day: TripDay) -> Bool {
        day.places.contains { $0.place.placeId == place.placeId }
    }

    var canSave: Bool {
        guard !isSaving, let detail, let selectedDay,
              let day = detail.days.first(where: { $0.dayNumber == selectedDay }) else { return false }
        return !alreadyIn(day: day)
    }

    // MARK: - 여행 목록

    func load() async {
        phase = .loading
        do {
            let page = try await client.page(.trips(page: 1, size: PageSize.max))
            let open = page.items.filter { $0.status != .past }
            // 이 지역 여행 먼저, 그 안에서는 서버 순서(가까운 여행 먼저) 그대로
            trips = open.filter(passesHere) + open.filter { !passesHere($0) }
            error = nil
            phase = .loaded
            let preferred = trips.first { $0.tripId == Self.lastTripId } ?? trips.first(where: passesHere)
            if selectedTripId == nil, let preferred { await select(preferred.tripId) }
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            self.error = error
            phase = .failed
        } catch {}
    }

    func select(_ tripId: Int64) async {
        guard tripId != selectedTripId || detail == nil else { return }
        selectedTripId = tripId
        detail = nil
        selectedDay = nil
        loadingDetail = true
        defer { if selectedTripId == tripId { loadingDetail = false } }
        do {
            let detail = try await client.data(.trip(id: tripId))
            guard selectedTripId == tripId else { return }
            use(detail)
        } catch let error as APIError {
            guard selectedTripId == tripId, error.kind != .cancelled else { return }
            message = error.userMessage
            selectedTripId = nil
        } catch {}
    }

    /// 방금 만든 여행 — 목록 맨 위에 넣고 바로 골라요
    func created(_ detail: TripDetail) {
        let summary = TripSummary(detail)
        trips.removeAll { $0.tripId == summary.tripId }
        trips.insert(summary, at: 0)
        phase = .loaded
        selectedTripId = detail.tripId
        use(detail)
    }

    private func use(_ detail: TripDetail) {
        self.detail = detail
        loadingDetail = false
        let today = DateOnly.today
        let todayNumber = detail.days.first { $0.date == today }?.dayNumber
        // 이미 담긴 날은 건너뛰어요
        let candidates = [todayNumber].compactMap { $0 } + detail.days.map(\.dayNumber)
        selectedDay = candidates.first { number in
            detail.days.first { $0.dayNumber == number }.map { !alreadyIn(day: $0) } ?? false
        } ?? detail.days.first?.dayNumber
    }

    // MARK: - 담기

    /// 담았으면 안내 문구, 못 담았으면 nil (`message`에 이유)
    func save() async -> String? {
        guard canSave, let detail, let selectedDay else { return nil }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await client.data(.addTripPlace(tripId: detail.tripId,
                                                    TripPlaceCreateBody(placeId: place.placeId, dayNumber: selectedDay)))
            Self.lastTripId = detail.tripId
            NotificationCenter.default.post(name: .egTripsChanged, object: nil)
            return "‘\(detail.title)’ \(selectedDay)일차에 담았어요"
        } catch let error as APIError {
            if error.kind != .cancelled { message = error.userMessage }
            return nil
        } catch {
            return nil
        }
    }
}
