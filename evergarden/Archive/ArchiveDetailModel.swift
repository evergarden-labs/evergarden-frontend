//
//  ArchiveDetailModel.swift
//  evergarden
//
//  아카이브 보기 화면의 상태 (ARCH-05)
//  - 목록에서 받은 요약으로 머리띠를 먼저 그리고, 상세를 받으면 쪽을 채워요
//  - 사진 주소는 1시간 뒤 만료되는 서명 주소라 화면에 들어올 때마다 새로 받아요
//  - 사진 넣기(5단계)도 여기서 — 테마 장수에 맞는 쪽 · 자리로 담고, 다시 받아서 새 사진이 있는 쪽으로 넘겨요
//  - 함께 편집 중(OPEN)이면 실시간 알림(ArchiveRealtime)을 받아 바로 바꿔 끼워요. 남이 바꾼 건 remoteNotice로 알려요
//
import Observation
import PhotosUI
import SwiftUI

@Observable
final class ArchiveDetailModel {
    enum Phase {
        case loading
        case loaded
        case failed(APIError)
    }

    let archiveId: Int64
    /// 상세를 받기 전까지 머리띠에 쓰는 요약
    private(set) var summary: ArchiveSummary
    private(set) var detail: ArchiveDetail?
    private(set) var phase: Phase = .loading
    private(set) var pages: [ArchivePage] = [ArchivePage(index: 0, items: [], decorations: [])]
    /// 지금 보고 있는 쪽 (0부터)
    var currentPage = 0
    /// 다시 받다가 실패 (토스트로)
    var transientMessage: String?

    let upload = ArchiveMediaUpload()
    let realtime: ArchiveRealtime
    /// 다른 사람이 방금 바꾼 것 — 꾸미기에서 내가 고른 사진이면 알려요 (ADR-028 마지막 저장이 이김)
    private(set) var remoteNotice: RemoteNotice?
    /// 내 userId — 실시간 알림에서 내 변경을 가려내요
    private(set) var myUserId: Int64?
    /// '다시 시도'에 쓸 마지막 선택
    @ObservationIgnored private var lastPicked: [PhotosPickerItem] = []
    @ObservationIgnored private let client: APIClient

    init(archive: ArchiveSummary, client: APIClient = .shared) {
        self.archiveId = archive.archiveId
        self.summary = archive
        self.client = client
        self.realtime = ArchiveRealtime(archiveId: archive.archiveId, client: client)
        connectRealtimeCallbacks()
    }

    /// 미리보기용
    init(preview detail: ArchiveDetail) {
        self.archiveId = detail.archiveId
        self.summary = detail.summary
        self.client = .shared
        self.realtime = ArchiveRealtime(archiveId: detail.archiveId)
        apply(detail)
        phase = .loaded
    }

    // MARK: - 화면에 쓰는 값

    var theme: ArchiveTheme { detail?.theme ?? summary.theme }
    var designKey: String { detail?.designKey ?? summary.designKey }
    var title: String { detail?.title ?? summary.title }
    var items: [ArchiveItem] { pages.flatMap(\.items) }
    var isEmpty: Bool { detail?.items.isEmpty ?? (summary.itemCount == 0) }
    var isReadOnly: Bool { detail?.isReadOnly ?? summary.isReadOnly }
    var canAddMedia: Bool { !isReadOnly && detail != nil }
    /// 설정 — 만든 사람은 늘(일정 · 삭제), 함께 만드는 사람은 편집 중일 때만 (이름 · 테마)
    var canOpenSettings: Bool {
        guard let detail else { return false }
        return detail.myRole == .owner || !detail.isReadOnly
    }

    var subtitle: String {
        if let detail {
            return ArchiveDetailText.subtitle(start: detail.startDate, end: detail.endDate, items: detail.items)
        }
        return [ArchiveFormatting.period(summary.startDate, summary.endDate), "사진 \(summary.itemCount)"]
            .compactMap { $0 }.joined(separator: " · ")
    }

    /// 함께하는 사람 — 나간 사람은 빼요
    var members: [Collaborator] {
        (detail?.collaborators ?? []).filter { $0.status == .joined }
    }

    // MARK: - 불러오기

    func load() async {
        do {
            apply(try await client.data(.archive(id: archiveId)))
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if detail == nil {
                phase = .failed(error)
            } else {
                transientMessage = error.userMessage
            }
        } catch {}
    }

    func retry() async {
        phase = .loading
        await load()
    }

    /// 서버가 돌려준 상세로 화면을 다시 그림 (꾸미기에서도 써요)
    func apply(_ detail: ArchiveDetail) {
        self.detail = detail
        summary = detail.summary
        pages = ArchivePaging.pages(theme: detail.theme, items: detail.items, decorations: detail.decorations)
        currentPage = min(currentPage, pages.count - 1)
    }

    /// 한 건 저장 결과를 바꿔 끼움
    func replaceItem(_ item: ArchiveItem) {
        guard var detail, let index = detail.items.firstIndex(where: { $0.itemId == item.itemId }) else { return }
        detail.items[index] = item
        apply(detail)
    }

    /// 스티커 붙이기 · 바꾸기 결과를 넣거나 바꿔 끼움 (zOrder 순서 유지)
    func upsertDecoration(_ decoration: ArchiveDecoration) {
        guard var detail else { return }
        if let index = detail.decorations.firstIndex(where: { $0.decorationId == decoration.decorationId }) {
            detail.decorations[index] = decoration
        } else {
            detail.decorations.append(decoration)
        }
        detail.decorations.sort { $0.zOrder < $1.zOrder }
        apply(detail)
    }

    func removeDecoration(id: Int64) {
        guard var detail else { return }
        detail.decorations.removeAll { $0.decorationId == id }
        apply(detail)
    }

    // MARK: - 실시간 (함께 편집)

    struct RemoteNotice: Equatable {
        let id = UUID()
        let nickname: String
        var itemId: Int64?
        var decorationId: Int64?
    }

    /// 함께 편집 중일 때만 붙어요. 보기 화면이 떠 있는 동안 (task가 끝나면 끊어요)
    func runRealtime() async {
        // 내가 누구인지는 함께 꾸미는 사람 화면('(나)' · '나예요')에서도 써요 — 공동 편집 전에도 받아 둬요
        if myUserId == nil {
            myUserId = try? await client.data(.myProfile()).userId
        }
        guard detail?.collaborationStatus == .open else {
            realtime.stop()
            return
        }
        realtime.start()
        // 화면을 떠나면(task 취소) sleep이 바로 끝나요 → 끊어요
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3600))
        }
        realtime.stop()
    }

    /// 지금 함께 편집하는 사람 수 (나 포함)
    var liveEditorCount: Int { realtime.activeEditors.count }

    private func connectRealtimeCallbacks() {
        realtime.onEvent = { [weak self] event in self?.handleRealtime(event) }
        realtime.onResync = { [weak self] in await self?.load() }
    }

    private func handleRealtime(_ event: ArchiveRealtimeEvent) {
        guard var detail else { return }
        let fromOther = event.actor.map { $0.userId != myUserId } ?? false
        switch event.kind {
        case .itemsAdded(let added):
            let known = Set(detail.items.map(\.itemId))
            detail.items += added.filter { !known.contains($0.itemId) }
            detail.items.sort { $0.sortOrder < $1.sortOrder }
            apply(detail)
        case .itemUpdated(let item):
            replaceItem(item)
            if fromOther, let actor = event.actor {
                remoteNotice = RemoteNotice(nickname: actor.nickname, itemId: item.itemId)
            }
        case .itemRemoved(let itemId):
            detail.items.removeAll { $0.itemId == itemId }
            apply(detail)
        case .layoutReplaced(let items):
            detail.items = items.sorted { $0.sortOrder < $1.sortOrder }
            apply(detail)
        case .decorationAdded(let decoration):
            upsertDecoration(decoration)
        case .decorationUpdated(let decoration):
            upsertDecoration(decoration)
            if fromOther, let actor = event.actor {
                remoteNotice = RemoteNotice(nickname: actor.nickname, decorationId: decoration.decorationId)
            }
        case .decorationRemoved(let decorationId):
            removeDecoration(id: decorationId)
        case .coverChanged, .archiveUpdated:
            // 바뀐 필드만 오거나(이름 · 테마) 대표 표시가 여러 항목에 걸쳐서 통째로 다시 받아요
            if fromOther { Task { await load() } }
        case .collaborationClosed:
            realtime.stop()
            Task { await load() }
        case .editorJoined(let editor):
            // 서버는 초대 수락을 따로 알리지 않아요 — 참여 중 목록에 없던 사람이 들어오면 다시 받아요
            let isJoined = detail.collaborators.contains { $0.userId == editor.userId && $0.status == .joined }
            if !isJoined { Task { await load() } }
        case .editorLeft:
            break
        }
    }

    // MARK: - 사진 넣기

    func addMedia(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        lastPicked = items
        let needsCover = detail?.coverImageUrl == nil
        let added = await upload.run(items, archiveId: archiveId, needsCover: needsCover) { [theme, pages] count in
            ArchiveSlots.newLayouts(count: count, theme: theme, pages: pages)
        }
        guard let first = added.first else { return }
        await load()
        if let page = ArchivePaging.pageIndex(of: first.itemId, in: pages) {
            currentPage = page
        }
    }

    func retryUpload() async {
        await addMedia(lastPicked)
    }
}
