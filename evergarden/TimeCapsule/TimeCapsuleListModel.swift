//
//  TimeCapsuleListModel.swift
//  evergarden
//
//  타임캡슐 목록 상태 (TC-02 · TC-06)
//  - '봉인된 캡슐': GET /time-capsules 중 아직 안 연 것. 열 수 있는 것을 맨 위로
//  - '열어본 기록': GET /time-capsules/opened (최근에 연 순)
//  - '보낸 캡슐': GET /time-capsules/sent — 내가 다른 사람에게 보낸 것 (봉인 중에도 제목 · 받는 사람 · 조건 · 상태)
//    받은 · 열어본 목록에는 나에게 쓴 것과 남이 나에게 보낸 것만 있어요
//  - 탭에 들어올 때마다 새로 받아요 (날짜가 지나 열 수 있게 됐을 수 있어서)
//  - 캡슐은 많지 않아 끝까지 다 받아요
//
import Foundation
import Observation

@Observable
final class TimeCapsuleListModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    enum Tab: Int, CaseIterable {
        case sealed
        case opened
        case sent

        var title: String {
            switch self {
            case .sealed: "봉인된 캡슐"
            case .opened: "열어본 기록"
            case .sent: "보낸 캡슐"
            }
        }
    }

    var tab: Tab = .sealed
    private(set) var phase: Phase = .loading
    private(set) var error: APIError?
    /// 아직 안 연 캡슐 (열 수 있는 것 먼저)
    private(set) var waiting: [TimeCapsuleSummary] = []
    private(set) var opened: [TimeCapsuleSummary] = []
    /// 내가 다른 사람에게 보낸 캡슐 (최신순)
    private(set) var sent: [TimeCapsuleSummary] = []

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private var loaded = false
    private static let maxPages = 10

    init(client: APIClient = .shared) {
        self.client = client
    }

    var items: [TimeCapsuleSummary] {
        switch tab {
        case .sealed: waiting
        case .opened: opened
        case .sent: sent
        }
    }
    var unlockableCount: Int { waiting.filter { $0.status == .unlockable }.count }
    /// 열 수 있는 것이 하나뿐이면 띠를 누를 때 바로 그 캡슐로
    var firstUnlockable: TimeCapsuleSummary? { waiting.first { $0.status == .unlockable } }

    func load() async {
        if !loaded { phase = .loading }
        do {
            let capsules = try await fetchAll { .timeCapsules(cursor: $0) }
            let openedCapsules = try await fetchAll { .openedTimeCapsules(cursor: $0) }
            let sentCapsules = try await fetchAll { .sentTimeCapsules(cursor: $0) }
            let notOpened = capsules.filter { $0.status != .opened }
            // 열 수 있는 것 먼저, 나머지는 서버 순서(최신순) 그대로
            waiting = notOpened.filter { $0.status == .unlockable } + notOpened.filter { $0.status == .sealed }
            opened = openedCapsules
            sent = sentCapsules
            loaded = true
            error = nil
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if !loaded {
                self.error = error
                phase = .failed
            }
        } catch {}
    }

    private func fetchAll(_ request: (String?) -> APIRequest<[TimeCapsuleSummary], CursorMeta>) async throws -> [TimeCapsuleSummary] {
        var all: [TimeCapsuleSummary] = []
        var cursor: String?
        for _ in 0..<Self.maxPages {
            let page = try await client.cursorPage(request(cursor))
            let known = Set(all.map(\.id))
            all += page.items.filter { !known.contains($0.id) }
            guard page.meta.hasNext, let next = page.meta.nextCursor else { break }
            cursor = next
        }
        return all
    }
}
