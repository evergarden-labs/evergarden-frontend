//
//  NotificationListModel.swift
//  evergarden
//
//  알림 목록 화면의 상태 (NOTI-01). 번호 방식 목록이라 아래로 내리면 다음 페이지를 이어 붙여요.
//  - 처음 불러오기 실패 → 화면 전체를 오류 화면으로
//  - 이미 목록이 있는데 새로고침 · 다음 페이지 실패 → 목록은 두고 토스트로만
//  - 읽음 처리 (NOTI-04): 먼저 화면에서 읽음으로 바꾸고, 실패하면 되돌리고 토스트
//
import Observation
import SwiftUI

@Observable
final class NotificationListModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var items: [AppNotification] = []
    private(set) var isLoadingMore = false
    private(set) var isMarkingAll = false
    private(set) var error: APIError?
    /// 목록이 있는 상태에서 난 실패 (토스트로)
    var transientMessage: String?

    @ObservationIgnored private var page = 0
    @ObservationIgnored private var hasNext = true
    @ObservationIgnored private let client: APIClient
    /// 배지와 같이 쓰는 안 읽은 개수. 화면이 붙여 줘요
    @ObservationIgnored var unread: UnreadNotifications?

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// 지금 받아 둔 알림 중 안 읽은 것
    var unreadCount: Int { items.filter { !$0.isRead }.count }

    // MARK: - 불러오기

    func loadIfNeeded() async {
        guard items.isEmpty, phase != .loaded else { return }
        await reload()
    }

    /// 처음 · 당겨서 새로고침 · 다시 시도
    func reload() async {
        if items.isEmpty { phase = .loading }
        do {
            let first = try await client.page(.notifications(page: 1))
            items = first.items
            page = 1
            hasNext = first.meta.hasNext
            error = nil
            phase = .loaded
            await unread?.refresh()
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if items.isEmpty {
                error = apiError
                phase = .failed
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    /// 목록 끝에 닿으면 다음 페이지
    func loadMoreIfNeeded(current item: AppNotification) async {
        guard hasNext, !isLoadingMore, item.id == items.last?.id else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.page(.notifications(page: page + 1))
            // 그사이 새 알림이 와서 밀린 항목은 빼고 붙여요
            let known = Set(items.map(\.id))
            items += next.items.filter { !known.contains($0.id) }
            page += 1
            hasNext = next.meta.hasNext
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }

    // MARK: - 읽음 (NOTI-04)

    /// 하나 읽음. 이미 읽은 알림이면 아무것도 안 해요
    func markRead(_ item: AppNotification) async {
        guard let index = items.firstIndex(where: { $0.id == item.id }), !items[index].isRead else { return }
        items[index].isRead = true
        unread?.decrement()
        do {
            _ = try await client.data(.markNotificationRead(id: item.id))
        } catch let apiError as APIError {
            // 그사이 목록이 바뀌었을 수 있어 id로 다시 찾아요
            if let i = items.firstIndex(where: { $0.id == item.id }) { items[i].isRead = false }
            await unread?.refresh()
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }

    /// 모두 읽음. 아직 안 받아 온 페이지의 알림까지 서버가 다 읽음으로 바꿔요
    func markAllRead() async {
        guard !isMarkingAll else { return }
        isMarkingAll = true
        defer { isMarkingAll = false }
        do {
            let result = try await client.data(.markAllNotificationsRead())
            for i in items.indices { items[i].isRead = true }
            unread?.set(result.unreadCount)
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }
}

// MARK: - 보여 주기

extension AppNotification {
    /// "방금 전" · "5분 전" · "2시간 전" · "어제" · "6월 10일" · "2025.12.24"
    func ago(now: Date = .now) -> String {
        let seconds = now.timeIntervalSince(createdAt)
        if seconds < 60 { return "방금 전" }
        if seconds < 3600 { return "\(Int(seconds / 60))분 전" }
        let calendar = Calendar.current
        if calendar.isDateInToday(createdAt) { return "\(Int(seconds / 3600))시간 전" }
        if calendar.isDateInYesterday(createdAt) { return "어제" }
        let sameYear = calendar.component(.year, from: createdAt) == calendar.component(.year, from: now)
        return createdAt.formatted(.dateTime.locale(Locale(identifier: "ko_KR"))
            .year(sameYear ? .omitted : .defaultDigits).month(.defaultDigits).day())
    }
}

extension NotificationKind {
    /// 디자인 '알림' 화면의 종류별 픽셀 그림
    var iconName: String {
        switch self {
        case .collabInvite: "pixel_icon_archive"
        case .capsuleUnlock: "notif_capsule_open"
        case .warning, .unknown: "pixel_icon_mymenu"
        }
    }

    var iconBackground: Color {
        switch self {
        case .collabInvite: Color.EG.greenTint
        case .capsuleUnlock: Color.EG.warningTint
        case .warning: Color.EG.errorTint
        case .unknown: Color.EG.surfaceSunken
        }
    }
}
