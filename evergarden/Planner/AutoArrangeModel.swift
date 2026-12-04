//
//  AutoArrangeModel.swift
//  evergarden
//
//  AI 순서 정리 미리보기 (PLAN-09) — 시안 AiRoute
//  - 서버가 날마다 이동(직선)이 가장 짧은 순서를 계산해 줌. 날짜는 그대로, 하루 안에서만 바꿈 (ADR-020)
//  - 미리보기는 저장되지 않음 (ADR-031). 날마다 '이 순서로 적용'을 눌러야 그날만 바뀜
//    (서버의 auto-arrange/apply는 모든 날을 한꺼번에 바꿔서, 순서 저장 API로 그날만 적용 — 되돌리기도 같은 길)
//
import Foundation
import Observation

@Observable
final class AutoArrangeModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 하루치 비교
    struct DayPlan: Identifiable {
        let day: TripDay
        /// 지금 순서
        let current: [TripPlace]
        /// 추천 순서
        let proposed: [PlaceSummary]
        let proposedIds: [Int64]

        var id: Int { day.dayNumber }
        var currentMeters: Double { GeoDistance.total(current.map(\.place)) }
        var proposedMeters: Double { GeoDistance.total(proposed) }
        /// 1m 넘게 줄어야 바꿀 만함 (반올림 차이 무시)
        var isBetter: Bool { proposedMeters < currentMeters - 1 && proposedIds != current.map(\.tripPlaceId) }
        /// 추천 순서의 n번째가 원래 몇 번이었는지
        func originalNumber(at index: Int) -> Int? {
            current.firstIndex { $0.tripPlaceId == proposedIds[index] }.map { $0 + 1 }
        }
    }

    let detail: TripDetailModel
    private(set) var phase: Phase = .loading
    private(set) var plans: [DayPlan] = []
    private(set) var error: APIError?
    var selectedDay: Int

    @ObservationIgnored private let client: APIClient

    init(detail: TripDetailModel, client: APIClient = .shared) {
        self.detail = detail
        self.client = client
        self.selectedDay = detail.currentDay?.dayNumber ?? 1
    }

    var currentPlan: DayPlan? {
        plans.first { $0.id == selectedDay } ?? plans.first
    }

    func load() async {
        phase = .loading
        error = nil
        do {
            let result = try await client.data(.autoArrange(tripId: detail.tripId))
            plans = makePlans(result)
            // 보던 날에 장소가 두 곳 안 되면 바꿀 게 있는 날로
            if !plans.contains(where: { $0.id == selectedDay }) {
                selectedDay = (plans.first { $0.isBetter } ?? plans.first)?.id ?? selectedDay
            }
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            error = apiError
            phase = .failed
        } catch {}
    }

    /// 장소가 두 곳 이상인 날만 (한 곳이면 순서가 없음)
    private func makePlans(_ result: AutoArrangeResult) -> [DayPlan] {
        let byDay = Dictionary(grouping: result.items, by: \.dayNumber)
        return detail.days.compactMap { day in
            guard day.places.count >= 2, let items = byDay[day.dayNumber] else { return nil }
            let sorted = items.sorted { $0.sortOrder < $1.sortOrder }
            return DayPlan(day: day, current: day.places,
                           proposed: sorted.map(\.place),
                           proposedIds: sorted.compactMap(\.tripPlaceId))
        }
    }
}
