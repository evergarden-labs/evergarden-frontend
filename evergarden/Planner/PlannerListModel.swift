//
//  PlannerListModel.swift
//  evergarden
//
//  일정 목록 화면의 상태 (PLAN-11). 번호 방식 목록이라 아래로 내리면 다음 페이지를 이어 붙입니다.
//
//  상태 처리 규칙 (다른 목록 화면도 이 모양을 따름):
//  - 처음 불러오기 실패 → 화면 전체를 오류 화면으로 (EGErrorStateView)
//  - 이미 목록이 있는데 새로고침·다음 페이지 실패 → 목록은 두고 토스트로만 알림
//
import Observation
import SwiftUI

@Observable
final class PlannerListModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(APIError.Kind)
    }

    private(set) var phase: Phase = .loading
    private(set) var trips: [TripSummary] = []
    private(set) var isLoadingMore = false
    /// 처음 불러오기 실패 때 화면에 보여줄 오류
    private(set) var error: APIError?
    /// 목록이 있는 상태에서 난 실패 (토스트로)
    var transientMessage: String?

    @ObservationIgnored private var page = 0
    @ObservationIgnored private var hasNext = true
    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// 미리보기용
    init(preview trips: [TripSummary], phase: Phase = .loaded) {
        self.client = .shared
        self.trips = trips
        self.phase = phase
        self.hasNext = false
    }

    // MARK: - 화면에 쓰는 묶음 (디자인: '다가오는 여행' · '지난 여행')

    /// 다가오는·진행 중 여행 (서버가 시작일 순으로 줌)
    var upcoming: [TripSummary] { trips.filter { $0.status != .past } }
    /// 지난 여행 (서버가 최근 순으로 줌)
    var past: [TripSummary] { trips.filter { $0.status == .past } }

    // MARK: - 불러오기

    /// 처음 들어올 때. 이미 불러왔으면 다시 부르지 않음
    func loadIfNeeded() async {
        guard trips.isEmpty, phase != .loaded else { return }
        await reload()
    }

    /// 당겨서 새로고침 · 다시 시도 · 일정을 만들거나 지운 뒤
    func reload() async {
        if trips.isEmpty { phase = .loading }
        do {
            let first = try await client.page(.trips(page: 1))
            trips = first.items
            page = 1
            hasNext = first.meta.hasNext
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if trips.isEmpty {
                error = apiError
                phase = .failed(apiError.kind)
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    /// 목록 끝에 닿으면 다음 페이지
    func loadMoreIfNeeded(current trip: TripSummary) async {
        guard hasNext, !isLoadingMore, trip.id == trips.last?.id else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.page(.trips(page: page + 1))
            // 그사이 새로고침 등으로 겹친 항목은 빼고 붙임
            let known = Set(trips.map(\.id))
            trips += next.items.filter { !known.contains($0.id) }
            page += 1
            hasNext = next.meta.hasNext
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }

    /// 상세 화면에서 지운 일정을 목록에서도 바로 뺌
    func remove(tripId: Int64) {
        trips.removeAll { $0.id == tripId }
    }
}

extension TripSummary {
    /// 방금 만든·고친 일정 상세로 목록 한 줄을 만듦
    init(_ detail: TripDetail) {
        self.init(tripId: detail.tripId, title: detail.title, startDate: detail.startDate, endDate: detail.endDate,
                  status: detail.status, regions: detail.regions, placeCount: detail.placeCount,
                  thumbnailUrl: detail.thumbnailUrl, linkedArchiveId: detail.linkedArchiveId)
    }
}
