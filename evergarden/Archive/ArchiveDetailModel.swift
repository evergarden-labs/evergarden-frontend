//
//  ArchiveDetailModel.swift
//  evergarden
//
//  아카이브 보기 화면의 상태 (ARCH-05)
//  - 목록에서 받은 요약으로 머리띠를 먼저 그리고, 상세를 받으면 쪽을 채워요
//  - 사진 주소는 1시간 뒤 만료되는 서명 주소라 화면에 들어올 때마다 새로 받아요
//  - 사진 넣기(5단계)도 여기서 — 테마 장수에 맞는 쪽 · 자리로 담고, 다시 받아서 새 사진이 있는 쪽으로 넘겨요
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
    /// '다시 시도'에 쓸 마지막 선택
    @ObservationIgnored private var lastPicked: [PhotosPickerItem] = []
    @ObservationIgnored private let client: APIClient

    init(archive: ArchiveSummary, client: APIClient = .shared) {
        self.archiveId = archive.archiveId
        self.summary = archive
        self.client = client
    }

    /// 미리보기용
    init(preview detail: ArchiveDetail) {
        self.archiveId = detail.archiveId
        self.summary = detail.summary
        self.client = .shared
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
