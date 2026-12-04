//
//  TripDetailModel.swift
//  evergarden
//
//  일정 상세 화면의 상태 (PLAN-03 상세 · PLAN-04 수정 · PLAN-05 삭제)
//
import Observation
import SwiftUI

@Observable
final class TripDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    let tripId: Int64
    private(set) var phase: Phase = .loading
    private(set) var trip: TripDetail?
    /// 처음 불러오기 실패 때 화면에 보여줄 오류
    private(set) var error: APIError?
    /// 지금 보고 있는 일자 (1부터)
    var selectedDay = 1

    @ObservationIgnored private let client: APIClient

    init(tripId: Int64, client: APIClient = .shared) {
        self.tripId = tripId
        self.client = client
    }

    /// 이미 받아 둔 일정으로 시작 (방금 만든 일정 · 미리보기)
    init(loaded trip: TripDetail) {
        self.tripId = trip.tripId
        self.client = .shared
        self.trip = trip
        self.phase = .loaded
    }

    // MARK: - 화면에 쓰는 값

    var days: [TripDay] { trip?.days ?? [] }

    var currentDay: TripDay? {
        days.first { $0.dayNumber == selectedDay } ?? days.first
    }

    var hasAnyPlace: Bool { (trip?.placeCount ?? 0) > 0 }

    // MARK: - 불러오기

    func load() async {
        if trip == nil { phase = .loading }
        do {
            let detail = try await client.data(.trip(id: tripId))
            apply(detail)
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if trip == nil {
                error = apiError
                phase = .failed
            }
        } catch {}
    }

    // MARK: - 수정 · 삭제

    /// 일정 정보 수정. 성공하면 화면을 새 내용으로 바꿈. 실패하면 오류를 던짐 (수정 시트가 보여줌)
    func update(_ body: TripUpdateBody) async throws {
        let detail = try await client.data(.updateTrip(id: tripId, body))
        apply(detail)
    }

    func delete() async throws {
        try await client.execute(.deleteTrip(id: tripId))
    }

    // MARK: - 담긴 장소 순서 바꾸기 · 다른 날로 옮기기 · 빼기 (PLAN-04)

    /// 순서를 바꾸거나 옮기는 중 — 끝날 때까지 다음 편집은 막음
    private(set) var isEditingPlaces = false

    /// 같은 날 안에서 순서 바꾸기. 화면에 먼저 반영하고 저장하며, 실패하면 원래대로 되돌림
    func move(inDay dayNumber: Int, from source: IndexSet, to destination: Int) async throws {
        guard let trip, var places = trip.days.first(where: { $0.dayNumber == dayNumber })?.places else { return }
        places.move(fromOffsets: source, toOffset: destination)
        try await saveOrder(trip.replacingPlaces([dayNumber: places]))
    }

    /// 두 날의 장소를 통째로 맞바꾸기. 바꾸기 전 일정을 돌려줌 (되돌리기용)
    @discardableResult
    func swapDays(_ first: Int, _ second: Int) async throws -> TripDetail? {
        guard let trip, first != second,
              let a = trip.days.first(where: { $0.dayNumber == first })?.places,
              let b = trip.days.first(where: { $0.dayNumber == second })?.places,
              !(a.isEmpty && b.isEmpty) else { return nil }
        try await saveOrder(trip.replacingPlaces([first: b, second: a]))
        return trip
    }

    /// 한 날의 장소를 전부 다른 날 끝에 붙이기. 바꾸기 전 일정을 돌려줌 (되돌리기용)
    @discardableResult
    func appendDay(_ source: Int, to target: Int) async throws -> TripDetail? {
        guard let trip, source != target,
              let moving = trip.days.first(where: { $0.dayNumber == source })?.places, !moving.isEmpty,
              let existing = trip.days.first(where: { $0.dayNumber == target })?.places else { return nil }
        try await saveOrder(trip.replacingPlaces([source: [], target: existing + moving]))
        return trip
    }

    /// 그날 순서를 통째로 바꿈 (AI 순서 정리 적용). 바꾸기 전 일정을 돌려줌 (되돌리기용).
    /// 그사이 그날 장소가 바뀌어 순서가 맞지 않으면 nil
    @discardableResult
    func applyOrder(inDay dayNumber: Int, tripPlaceIds: [Int64]) async throws -> TripDetail? {
        guard let trip, let places = trip.days.first(where: { $0.dayNumber == dayNumber })?.places else { return nil }
        let byId = Dictionary(uniqueKeysWithValues: places.map { ($0.tripPlaceId, $0) })
        guard tripPlaceIds.count == places.count, Set(tripPlaceIds) == Set(byId.keys) else { return nil }
        try await saveOrder(trip.replacingPlaces([dayNumber: tripPlaceIds.compactMap { byId[$0] }]))
        return trip
    }

    /// 날 바꾸기·붙이기를 되돌림 — 바꾸기 전 날짜·순서를 그대로 다시 저장.
    /// 그사이 담거나 뺀 장소가 있어 되돌릴 수 없으면 false
    func revertOrder(to snapshot: TripDetail) async throws -> Bool {
        guard let trip else { return false }
        // 그사이 담거나 뺀 장소가 있으면 예전 순서로 못 돌림 (서버가 전부를 받아야 함)
        let current = Set(trip.allPlaces.map(\.tripPlaceId))
        guard current == Set(snapshot.allPlaces.map(\.tripPlaceId)) else { return false }
        let byId = Dictionary(uniqueKeysWithValues: trip.allPlaces.map { ($0.tripPlaceId, $0) })
        var placesByDay: [Int: [TripPlace]] = [:]
        for day in trip.days {
            placesByDay[day.dayNumber] = snapshot.days.first { $0.dayNumber == day.dayNumber }?
                .places.compactMap { byId[$0.tripPlaceId] } ?? []
        }
        try await saveOrder(trip.replacingPlaces(placesByDay))
        return true
    }

    /// 담긴 장소 전부의 날짜·순서를 저장. 화면에 먼저 반영하고, 실패하면 원래대로 되돌림
    private func saveOrder(_ edited: TripDetail) async throws {
        guard let trip, !isEditingPlaces, edited != trip else { return }
        isEditingPlaces = true
        defer { isEditingPlaces = false }
        self.trip = edited
        do {
            // 서버는 담긴 장소 전부를 받아야 함 (일부만 보내면 400)
            let items = edited.days.flatMap { day in
                day.places.enumerated().map { index, stop in
                    TripPlaceOrderBody.Item(tripPlaceId: stop.tripPlaceId, dayNumber: day.dayNumber, sortOrder: index + 1)
                }
            }
            apply(try await client.data(.reorderTripPlaces(tripId: tripId, TripPlaceOrderBody(items: items))))
        } catch {
            self.trip = trip
            // 그사이 다른 곳에서 바뀌었을 수 있으니 서버 기준으로 다시 맞춤
            await load()
            throw error
        }
    }

    /// 다른 날 맨 끝으로 옮기기
    func move(_ stop: TripPlace, toDay dayNumber: Int) async throws {
        guard !isEditingPlaces, stop.dayNumber != dayNumber else { return }
        isEditingPlaces = true
        defer { isEditingPlaces = false }
        _ = try await client.data(.updateTripPlace(tripId: tripId, tripPlaceId: stop.tripPlaceId,
                                                   TripPlaceUpdateBody(dayNumber: dayNumber)))
        await load()
    }

    /// 일정에서 빼기. 화면에서 먼저 지우고, 실패하면 다시 불러옴
    func remove(_ stop: TripPlace) async throws {
        guard let trip, !isEditingPlaces,
              let places = trip.days.first(where: { $0.dayNumber == stop.dayNumber })?.places else { return }
        isEditingPlaces = true
        defer { isEditingPlaces = false }
        self.trip = trip.replacingPlaces([stop.dayNumber: places.filter { $0.id != stop.id }])
        do {
            try await client.execute(.removeTripPlace(tripId: tripId, tripPlaceId: stop.tripPlaceId))
        } catch let apiError as APIError where apiError.code == .tripPlaceNotFound {
            // 이미 빠져 있음 — 뺀 것으로 봄
        } catch {
            self.trip = trip
            await load()
            throw error
        }
        await load()
    }

    /// 방금 뺀 장소를 같은 날 같은 자리에 다시 담기 ('되돌리기')
    func restore(_ stop: TripPlace) async throws {
        guard !isEditingPlaces else { return }
        isEditingPlaces = true
        defer { isEditingPlaces = false }
        let dayCount = days.first { $0.dayNumber == stop.dayNumber }?.places.count ?? 0
        _ = try await client.data(.addTripPlace(tripId: tripId, TripPlaceCreateBody(
            placeId: stop.place.placeId, dayNumber: stop.dayNumber,
            sortOrder: min(stop.sortOrder, dayCount + 1), memo: stop.memo)))
        await load()
    }

    private func apply(_ detail: TripDetail) {
        trip = detail
        // 기간이 줄어 보던 날이 사라졌으면 1일차로
        if !detail.days.contains(where: { $0.dayNumber == selectedDay }) {
            selectedDay = detail.days.first?.dayNumber ?? 1
        }
    }
}

// MARK: - 기간을 줄일 때 미리 막기 (ADR-041)

extension TripDetail {
    /// 몇몇 날의 장소 목록을 바꾼 사본 (그날 순서는 1부터 다시 매김). 화면에 먼저 반영할 때 씀
    func replacingPlaces(_ placesByDay: [Int: [TripPlace]]) -> TripDetail {
        let newDays = days.map { day -> TripDay in
            guard let places = placesByDay[day.dayNumber] else { return day }
            let renumbered = places.enumerated().map { index, stop in
                TripPlace(tripPlaceId: stop.tripPlaceId, place: stop.place, dayNumber: day.dayNumber,
                          sortOrder: index + 1, memo: stop.memo)
            }
            return TripDay(dayNumber: day.dayNumber, date: day.date, places: renumbered)
        }
        return TripDetail(tripId: tripId, title: title, startDate: startDate, endDate: endDate, status: status,
                          regions: regions, placeCount: newDays.reduce(0) { $0 + $1.places.count },
                          thumbnailUrl: thumbnailUrl, linkedArchiveId: linkedArchiveId, days: newDays,
                          originTripId: originTripId)
    }

    /// 새 기간이면 사라지는 날 중 장소가 담긴 날 (dayNumber, 장소 수). 비어 있으면 줄여도 됨
    func displacedDays(newStart: DateOnly, newEnd: DateOnly) -> [(dayNumber: Int, placeCount: Int)] {
        let newLength = newStart.days(until: newEnd) + 1
        return days
            .filter { $0.dayNumber > newLength && !$0.places.isEmpty }
            .map { ($0.dayNumber, $0.places.count) }
    }
}
