//
//  NotificationListModel.swift
//  evergarden
//
//  알림 목록 화면의 상태 (NOTI-01). 번호 방식 목록이라 아래로 내리면 다음 페이지를 이어 붙여요.
//  - 처음 불러오기 실패 → 화면 전체를 오류 화면으로
//  - 이미 목록이 있는데 새로고침 · 다음 페이지 실패 → 목록은 두고 토스트로만
//  - 읽음 처리 (NOTI-04): 먼저 화면에서 읽음으로 바꾸고, 실패하면 되돌리고 토스트
//  - 공동 편집 초대 수락 · 거절 (NOTI-02 · ARCH-11 · ARCH-18)
//    알림에는 초대가 아직 유효한지 없어서, 누른 결과를 기기에 기억해 두고 버튼 대신 결과를 보여 줘요.
//    이미 처리됐거나 공동 편집이 끝난 초대는 서버 오류 코드로 알아내요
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
    /// 초대에 답한 결과 (알림 id별, 기기에 저장)
    private(set) var inviteOutcomes: [Int64: InviteOutcome]
    /// 지금 수락 · 거절 중인 알림
    private(set) var respondingId: Int64?
    /// 수락하고 들어갈 아카이브
    var openArchive: ArchiveSummary?

    @ObservationIgnored private var page = 0
    @ObservationIgnored private var hasNext = true
    @ObservationIgnored private let client: APIClient
    /// 배지와 같이 쓰는 안 읽은 개수. 화면이 붙여 줘요
    @ObservationIgnored var unread: UnreadNotifications?

    @ObservationIgnored private let defaults: UserDefaults

    init(client: APIClient = .shared, defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        inviteOutcomes = InviteOutcome.load(from: defaults)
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

    // MARK: - 초대 수락 · 거절

    /// 초대 알림이면 버튼을 보일지, 결과를 보일지. 초대가 아니면 nil
    func inviteState(of item: AppNotification) -> InviteState? {
        guard item.type == .collabInvite, item.targetType == .archive, item.targetId != nil else { return nil }
        if let outcome = inviteOutcomes[item.id] { return .answered(outcome) }
        return .pending(busy: respondingId == item.id)
    }

    /// 수락하면 읽음으로 바꾸고 그 아카이브로 들어가요
    func accept(_ item: AppNotification) async {
        guard let archiveId = item.targetId, respondingId == nil else { return }
        respondingId = item.id
        defer { respondingId = nil }
        do {
            _ = try await client.data(.acceptCollaboration(archiveId: archiveId))
            record(.accepted, for: item)
            await markRead(item)
            await open(archiveId: archiveId)
        } catch let apiError as APIError {
            switch apiError.code {
            case .alreadyCollaborator?:
                // 다른 기기에서 이미 수락했어요 — 그대로 들어가요
                record(.accepted, for: item)
                await markRead(item)
                await open(archiveId: archiveId)
            case .notCollaborator?:
                record(.unavailable, for: item)
                await markRead(item)
                transientMessage = "취소됐거나 이미 거절한 초대예요."
            case .collaborationClosed?:
                record(.unavailable, for: item)
                await markRead(item)
                transientMessage = "공동 편집이 끝난 아카이브라 함께할 수 없어요."
            case .archiveNotFound?:
                record(.unavailable, for: item)
                await markRead(item)
                transientMessage = "지워진 아카이브예요."
            default:
                if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
            }
        } catch {}
    }

    /// 거절하면 서버에서 초대가 지워져요. 다시 함께하려면 새로 초대받아야 해요
    func decline(_ item: AppNotification) async {
        guard let archiveId = item.targetId, respondingId == nil else { return }
        respondingId = item.id
        defer { respondingId = nil }
        do {
            _ = try await client.data(.declineCollaboration(archiveId: archiveId))
            record(.declined, for: item)
            await markRead(item)
        } catch let apiError as APIError {
            switch apiError.code {
            case .alreadyCollaborator?:
                record(.accepted, for: item)
                await markRead(item)
                transientMessage = "이미 수락한 초대예요. 빠지려면 아카이브 설정에서 나가기를 눌러 주세요."
            case .notCollaborator?, .archiveNotFound?:
                record(.unavailable, for: item)
                await markRead(item)
                transientMessage = "이미 처리됐거나 사라진 초대예요."
            default:
                if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
            }
        } catch {}
    }

    private func record(_ outcome: InviteOutcome, for item: AppNotification) {
        inviteOutcomes[item.id] = outcome
        InviteOutcome.save(inviteOutcomes, to: defaults)
    }

    /// 상세를 받아 요약으로 들어가요 (목록에서 들어갈 때와 같은 화면)
    private func open(archiveId: Int64) async {
        do {
            openArchive = try await client.data(.archive(id: archiveId)).summary
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }
}

// MARK: - 초대 상태

/// 초대에 답한 결과
enum InviteOutcome: String {
    case accepted
    case declined
    /// 취소됐거나 공동 편집이 끝났거나 아카이브가 지워진 초대
    case unavailable

    var label: String {
        switch self {
        case .accepted: "수락했어요"
        case .declined: "거절했어요"
        case .unavailable: "더 이상 받을 수 없는 초대예요"
        }
    }

    private static let key = "notification.inviteOutcomes"

    static func load(from defaults: UserDefaults) -> [Int64: InviteOutcome] {
        let raw = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        return Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
            guard let id = Int64(key), let outcome = InviteOutcome(rawValue: value) else { return nil }
            return (id, outcome)
        })
    }

    static func save(_ outcomes: [Int64: InviteOutcome], to defaults: UserDefaults) {
        defaults.set(Dictionary(uniqueKeysWithValues: outcomes.map { (String($0.key), $0.value.rawValue) }), forKey: key)
    }
}

enum InviteState: Equatable {
    case pending(busy: Bool)
    case answered(InviteOutcome)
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
