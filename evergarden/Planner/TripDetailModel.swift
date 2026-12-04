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
    /// 새 기간이면 사라지는 날 중 장소가 담긴 날 (dayNumber, 장소 수). 비어 있으면 줄여도 됨
    func displacedDays(newStart: DateOnly, newEnd: DateOnly) -> [(dayNumber: Int, placeCount: Int)] {
        let newLength = newStart.days(until: newEnd) + 1
        return days
            .filter { $0.dayNumber > newLength && !$0.places.isEmpty }
            .map { ($0.dayNumber, $0.places.count) }
    }
}
