//
//  ArchiveEditModel.swift
//  evergarden
//
//  아카이브 꾸미기 (ARCH-06 · ARCH-07 · ARCH-08) — 보기 화면과 같은 ArchiveDetailModel을 함께 써요
//  - 폴라로이드 · 스크랩북: 끌어서 옮기기 · 모서리로 크기 · 손잡이로 회전 → 손을 떼면 그 한 건만 저장(PATCH)
//  - 책 · 앨범: 정해진 칸이라 순서만 바꿔요 → 읽는 순서대로 다시 채워 통째로 저장(PUT)
//  - 캡션 · 대표 사진 · 빼기 · 다른 쪽으로 옮기기 · 자동 배치(촬영 순서대로 다시 놓기, 미리 보고 적용)
//  - 스티커(ARCH-19 · ARCH-20): 서랍에서 골라 지금 쪽 가운데에 붙이고, 끌어서 옮기기 · 크기 · 회전 · 맨 앞 · 떼기
//    테마와 상관없이 사진 위에 자유롭게 놓여요. 손을 떼면 그 한 개만 저장(PATCH)
//
//  서버 기본 배치(layout 없이 담긴 사진)는 앱이 디자인 자리에 '그려만' 두고 있어서(ArchivePaging),
//  처음 하나를 고칠 때 보이는 그대로 모든 항목의 쪽 · 자리를 한 번 저장해요(ensurePlaced).
//  그래야 한 장을 옮겼을 때 나머지 사진들이 다른 쪽으로 밀리지 않아요.
//
import Observation
import SwiftUI

@Observable
final class ArchiveEditModel {
    enum SaveState: Equatable {
        case idle
        case saving
        case saved
        case failed
    }

    let archive: ArchiveDetailModel
    /// 고른 사진
    var selectedId: Int64?
    private(set) var saveState: SaveState = .idle
    /// 자동 배치 미리보기 — 적용하기 전엔 저장하지 않아요
    private(set) var preview: [ArchiveItem]?
    /// 끄는 중인 배치. 손을 떼면 저장하고 지워요
    var live: [Int64: ArchiveLayout] = [:]
    /// 고른 스티커 — 사진과 스티커는 한 번에 하나만 골라요
    private(set) var selectedStickerId: Int64?
    /// 끄는 중인 스티커 배치
    var liveSticker: [Int64: ArchiveLayout] = [:]
    /// 스티커 서랍
    var showsStickerDrawer = false

    @ObservationIgnored private let client: APIClient

    init(archive: ArchiveDetailModel, client: APIClient = .shared) {
        self.archive = archive
        self.client = client
    }

    // MARK: - 화면에 쓰는 값

    var theme: ArchiveTheme { archive.theme }
    /// 자유 배치 테마 — 옮기기 · 크기 · 회전
    var isFreeLayout: Bool { theme == .polaroid || theme == .scrapbook }
    var isPreviewing: Bool { preview != nil }

    var pages: [ArchivePage] {
        guard let preview else { return archive.pages }
        return ArchivePaging.pages(theme: theme, items: preview, decorations: archive.detail?.decorations ?? [])
    }

    var page: ArchivePage {
        let pages = pages
        return pages[min(max(archive.currentPage, 0), pages.count - 1)]
    }

    var selected: ArchiveItem? {
        guard let selectedId, !isPreviewing else { return nil }
        return archive.items.first { $0.itemId == selectedId }
    }

    /// 그릴 자리 — 끄는 중이면 그 값, 서버 기본 배치면 디자인 자리
    func layout(of item: ArchiveItem, at indexInPage: Int) -> ArchiveLayout {
        live[item.itemId] ?? ArchiveSlots.placed(item, at: indexInPage, theme: theme)
    }

    func pageIndex(of item: ArchiveItem) -> Int {
        ArchivePaging.pageIndex(of: item.itemId, in: archive.pages) ?? archive.currentPage
    }

    /// 읽는 순서(쪽 → 쪽 안 순서)로 몇 번째인지, 전체 몇 장인지
    func readingPosition(of item: ArchiveItem) -> (index: Int, count: Int) {
        let list = placedInReadingOrder()
        return (list.firstIndex { $0.itemId == item.itemId } ?? 0, list.count)
    }

    func select(_ item: ArchiveItem?) {
        guard !isPreviewing else { return }
        selectedId = item?.itemId
        if item != nil {
            selectedStickerId = nil
            showsStickerDrawer = false
        }
    }

    /// 빈 곳을 누르면 — 사진 · 스티커 고른 것 모두 풀기
    func clearSelection() {
        selectedId = nil
        selectedStickerId = nil
    }

    var selectedSticker: ArchiveDecoration? {
        guard let selectedStickerId, !isPreviewing else { return nil }
        return archive.detail?.decorations.first { $0.decorationId == selectedStickerId }
    }

    func selectSticker(_ decoration: ArchiveDecoration?) {
        guard !isPreviewing else { return }
        selectedStickerId = decoration?.decorationId
        if decoration != nil {
            selectedId = nil
            showsStickerDrawer = false
        }
    }

    func toggleStickerDrawer() {
        guard !isPreviewing else { return }
        showsStickerDrawer.toggle()
        if showsStickerDrawer {
            selectedId = nil
            selectedStickerId = nil
        }
    }

    func stickerLayout(of decoration: ArchiveDecoration) -> ArchiveLayout {
        liveSticker[decoration.decorationId] ?? decoration.layout
    }

    var canAddSticker: Bool { (archive.detail?.decorations.count ?? 0) < ArchiveLayoutLimit.maxStickers }

    // MARK: - 자유 배치 (폴라로이드 · 스크랩북)

    /// 손을 뗐을 때 — 그 한 건만 저장
    func commitLayout(_ item: ArchiveItem, _ layout: ArchiveLayout, page: Int? = nil) async {
        live[item.itemId] = layout
        let target = page ?? pageIndex(of: item)
        await perform {
            try await ensurePlaced()
            var next = layout
            next.page = target
            let saved = try await client.data(.updateArchiveItem(archiveId: archive.archiveId, itemId: item.itemId,
                                                                  ArchiveItemUpdateBody(layout: next)))
            archive.replaceItem(saved)
        }
        live[item.itemId] = nil
    }

    /// 다른 쪽으로 — 자리는 그대로, 쪽만 바꿔요. 마지막 쪽 다음이면 새 쪽
    func moveToPage(_ item: ArchiveItem, by delta: Int) async {
        let current = pageIndex(of: item)
        let target = current + delta
        guard target >= 0, target <= min(archive.pages.count, ArchiveLayoutLimit.maxPage) else { return }
        let index = archive.pages[current].items.firstIndex { $0.itemId == item.itemId } ?? 0
        await commitLayout(item, layout(of: item, at: index), page: target)
        archive.currentPage = target
    }

    /// 맨 앞 · 맨 뒤 — 같은 쪽에서 나중 순서가 위에 그려져요
    func bringToFront(_ item: ArchiveItem, front: Bool) async {
        var list = placedInReadingOrder().sorted { $0.sortOrder < $1.sortOrder }
        guard let index = list.firstIndex(where: { $0.itemId == item.itemId }) else { return }
        let moving = list.remove(at: index)
        if front { list.append(moving) } else { list.insert(moving, at: 0) }
        for index in list.indices { list[index].sortOrder = index + 1 }
        await perform { try await saveAll(list) }
    }

    // MARK: - 정해진 칸 (책 · 앨범)

    /// 앞 · 뒤 칸과 자리 바꾸기 (쪽을 넘어가도 돼요)
    func moveInOrder(_ item: ArchiveItem, by delta: Int) async {
        var list = placedInReadingOrder()
        guard let index = list.firstIndex(where: { $0.itemId == item.itemId }) else { return }
        let target = index + delta
        guard list.indices.contains(target) else { return }
        list.swapAt(index, target)
        let packed = repacked(list)
        await perform { try await saveAll(packed) }
        if let page = ArchivePaging.pageIndex(of: item.itemId, in: archive.pages) { archive.currentPage = page }
    }

    // MARK: - 캡션 · 대표 · 빼기

    func saveCaption(_ item: ArchiveItem, _ text: String) async {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ArchiveLayoutLimit.caption))
        guard trimmed != (item.caption ?? "") else { return }
        await perform {
            let body = trimmed.isEmpty ? ArchiveItemUpdateBody(clearCaption: true) : ArchiveItemUpdateBody(caption: trimmed)
            archive.replaceItem(try await client.data(.updateArchiveItem(archiveId: archive.archiveId,
                                                                          itemId: item.itemId, body)))
        }
    }

    /// 대표 사진 — 영상은 대표가 될 수 없어요
    func makeCover(_ item: ArchiveItem) async {
        guard item.media.type == .image, !item.isCover else { return }
        await perform {
            archive.apply(try await client.data(.setArchiveCover(id: archive.archiveId, itemId: item.itemId)))
        }
    }

    /// 아카이브에서 빼기 — 사진 파일은 남아요. 책 · 앨범은 빈 칸 없이 당겨 채워요
    func remove(_ item: ArchiveItem) async {
        if selectedId == item.itemId { selectedId = nil }
        let rest = placedInReadingOrder().filter { $0.itemId != item.itemId }
        await perform {
            if isFreeLayout { try await ensurePlaced() }
            _ = try await client.data(.removeArchiveItem(archiveId: archive.archiveId, itemId: item.itemId))
            if !isFreeLayout, !rest.isEmpty {
                // 서버가 남은 순서를 1부터 다시 채우므로 같은 규칙으로 맞춰 보내요
                try await saveAll(repacked(rest))
            } else {
                await archive.load()
            }
        }
    }

    // MARK: - 스티커

    /// 지금 쪽 가운데에 붙이고 바로 골라 둬요
    func addSticker(_ sticker: ArchiveSticker) async {
        guard canAddSticker else {
            archive.transientMessage = "스티커는 한 아카이브에 \(ArchiveLayoutLimit.maxStickers)개까지 붙일 수 있어요."
            return
        }
        showsStickerDrawer = false
        let layout = ArchiveStickerSize.initialLayout(for: sticker, page: min(archive.currentPage, ArchiveLayoutLimit.maxPage))
        await perform {
            let added = try await client.data(.addArchiveDecoration(archiveId: archive.archiveId,
                                                                    stickerKey: sticker.stickerKey, layout: layout))
            archive.upsertDecoration(added)
            selectSticker(added)
        }
    }

    /// 손을 뗐을 때 — 그 한 개만 저장
    func commitSticker(_ decoration: ArchiveDecoration, _ layout: ArchiveLayout) async {
        liveSticker[decoration.decorationId] = layout
        var next = layout
        next.page = decoration.layout.page ?? archive.currentPage
        await perform {
            archive.upsertDecoration(try await client.data(.updateArchiveDecoration(
                archiveId: archive.archiveId, decorationId: decoration.decorationId,
                ArchiveDecorationUpdateBody(layout: next))))
        }
        liveSticker[decoration.decorationId] = nil
    }

    /// 다른 스티커보다 위로
    func stickerToFront(_ decoration: ArchiveDecoration) async {
        let top = archive.detail?.decorations.map(\.zOrder).max() ?? 0
        guard decoration.zOrder < top || archive.detail?.decorations.filter({ $0.zOrder == top }).count ?? 0 > 1 else { return }
        await perform {
            archive.upsertDecoration(try await client.data(.updateArchiveDecoration(
                archiveId: archive.archiveId, decorationId: decoration.decorationId,
                ArchiveDecorationUpdateBody(zOrder: top + 1))))
        }
    }

    func removeSticker(_ decoration: ArchiveDecoration) async {
        if selectedStickerId == decoration.decorationId { selectedStickerId = nil }
        await perform {
            _ = try await client.data(.removeArchiveDecoration(archiveId: archive.archiveId,
                                                                decorationId: decoration.decorationId))
            archive.removeDecoration(id: decoration.decorationId)
        }
    }

    // MARK: - 자동 배치

    /// 촬영 순서대로 테마 장수 · 디자인 자리에 다시 놓은 모습을 미리 보여 줘요
    func startAutoArrange() {
        let list = placedInReadingOrder().enumerated().sorted { lhs, rhs in
            switch (lhs.element.media.takenAt, rhs.element.media.takenAt) {
            case let (l?, r?) where l != r: return l < r
            case (.some, nil): return true
            case (nil, .some): return false
            default: return lhs.offset < rhs.offset
            }
        }.map(\.element)
        selectedId = nil
        selectedStickerId = nil
        showsStickerDrawer = false
        preview = repacked(list)
        archive.currentPage = 0
    }

    func cancelAutoArrange() {
        preview = nil
        archive.currentPage = min(archive.currentPage, archive.pages.count - 1)
    }

    func applyAutoArrange() async {
        guard let preview else { return }
        await perform { try await saveAll(preview) }
        self.preview = nil
    }

    // MARK: - 저장

    /// 보이는 그대로(쪽 · 자리) 모든 항목 — 읽는 순서
    private func placedInReadingOrder() -> [ArchiveItem] {
        archive.pages.flatMap { page in
            page.items.enumerated().map { index, item in
                var copy = item
                if ArchiveSlots.isServerDefault(item.layout) { copy.layout = ArchiveSlots.slot(theme, at: index) }
                copy.layout.page = page.index
                return copy
            }
        }
    }

    /// 읽는 순서대로 테마 장수씩 쪽을 나누고 디자인 자리에 놓음
    private func repacked(_ list: [ArchiveItem]) -> [ArchiveItem] {
        let per = ArchivePaging.perPage(theme)
        return list.enumerated().map { index, item in
            var copy = item
            var layout = ArchiveSlots.slot(theme, at: index % per)
            layout.page = min(index / per, ArchiveLayoutLimit.maxPage)
            copy.layout = layout
            copy.sortOrder = index + 1
            return copy
        }
    }

    /// 서버 기본 배치가 남아 있으면 보이는 그대로 한 번 저장
    private func ensurePlaced() async throws {
        guard archive.items.contains(where: { ArchiveSlots.isServerDefault($0.layout) }) else { return }
        try await saveAll(placedInReadingOrder())
    }

    private func saveAll(_ items: [ArchiveItem]) async throws {
        guard !items.isEmpty else { return }
        archive.apply(try await client.data(.saveArchiveLayout(id: archive.archiveId, items: items)))
    }

    /// 저장 상태 표시 + 실패하면 알리고 서버 상태로 되돌림
    private func perform(_ work: () async throws -> Void) async {
        saveState = .saving
        do {
            try await work()
            saveState = .saved
        } catch let error as APIError {
            if error.kind == .cancelled {
                saveState = .idle
                return
            }
            saveState = .failed
            archive.transientMessage = error.userMessage
            await archive.load()
        } catch {
            saveState = .failed
        }
    }
}

/// 서버 검증 범위 (ADR-076 · ADR-029)
nonisolated enum ArchiveLayoutLimit {
    static let maxPage = 99
    static let caption = 300
    /// 자유 배치에서 사진 폭(쪽 폭 대비) 최소 · 최대
    static let minWidth = 0.15
    static let maxWidth = 0.9
    /// 한 아카이브에 붙일 수 있는 스티커 수 (서버 MAX_DECORATIONS_PER_ARCHIVE)
    static let maxStickers = 100
}

/// 스티커 크기 — 디자인에서 긴 변 34pt(쪽 폭 362 기준)로 붙여요
nonisolated enum ArchiveStickerSize {
    static let initialSide: Double = 34
    /// 긴 변이 쪽 폭에서 차지하는 비율 최소 · 최대
    static let minSide = 0.05
    static let maxSide = 0.5

    /// 지금 쪽 가운데, 그림 비율 그대로
    static func initialLayout(for sticker: ArchiveSticker, page: Int) -> ArchiveLayout {
        let natural = sticker.naturalSize
        let longest = max(natural.width, natural.height)
        let width = initialSide * natural.width / longest / ArchivePaging.designWidth
        let height = initialSide * natural.height / longest / (ArchivePaging.designWidth / ArchivePaging.pageAspect)
        return ArchiveLayout(x: rounded(0.5 - width / 2), y: rounded(0.5 - height / 2),
                             width: rounded(width), height: rounded(height), rotation: 0, page: page)
    }

    static func rounded(_ value: Double) -> Double { (value * 1000).rounded() / 1000 }
}
