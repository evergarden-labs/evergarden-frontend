//
//  ArchivePaging.swift
//  evergarden
//
//  아카이브를 쪽으로 나누기 (ARCH-05 보기 · 테마별 화면)
//
//  디자인은 네 테마 모두 쪽을 넘기는 방식이에요. 쪽 번호는 서버 배치의 layout.page(ADR-076, 0부터)
//  - 앱이 사진을 담을 때 테마별 장수에 맞춰 page와 디자인 자리를 함께 보내요 (`ArchiveSlots.newLayouts`)
//  - 서버 기본 배치(layout 없이 담긴 것)는 테마 상관없이 한 쪽에 3장이라, 아직 자리를 안 정한 것으로 보고
//    1쪽부터 테마 장수대로 다시 나눠 그려요 (자리를 정한 사진이 있는 쪽은 건너뜀)
//
//  좌표: x · width는 쪽 폭, y · height는 쪽 높이에 대한 비율(0 ~ 1). 쪽 모양은 테마 상관없이 362 × 440 비율이에요.
//
import CoreGraphics
import Foundation

/// 한 쪽에 놓인 것
nonisolated struct ArchivePage: Identifiable, Hashable, Sendable {
    let index: Int
    var items: [ArchiveItem]
    var decorations: [ArchiveDecoration]

    var id: Int { index }
}

nonisolated enum ArchivePaging {
    /// 쪽 가로 ÷ 세로 (디자인 362 × 440)
    static let pageAspect: CGFloat = 362.0 / 440.0
    /// 디자인 기준 쪽 폭 — 글자 · 테두리를 이 폭에 맞춰 키우고 줄여요
    static let designWidth: CGFloat = 362

    /// 한 쪽에 넣는 장수 (디자인 기준)
    static func perPage(_ theme: ArchiveTheme) -> Int {
        switch theme {
        case .book: 1
        case .album: 4
        case .polaroid: 5
        case .scrapbook: 4
        }
    }

    /// 항목 · 스티커를 쪽으로 나눔. 사진이 없어도 빈 쪽 하나는 있어요
    static func pages(theme: ArchiveTheme, items: [ArchiveItem], decorations: [ArchiveDecoration]) -> [ArchivePage] {
        let sorted = items.sorted { $0.sortOrder < $1.sortOrder }
        let placed = sorted.filter { !ArchiveSlots.isServerDefault($0.layout) }
        let unplaced = sorted.filter { ArchiveSlots.isServerDefault($0.layout) }

        var itemPage: [(Int, ArchiveItem)] = placed.map { (max(0, $0.layout.page ?? 0), $0) }
        // 자리를 안 정한 것은 1쪽부터 테마 장수대로 채우고, 자리를 정한 사진이 있는 쪽은 건너뛰어요
        let taken = Set(itemPage.map(\.0))
        let per = perPage(theme)
        var page = 0
        var filled = 0
        for item in unplaced {
            while taken.contains(page) { page += 1; filled = 0 }
            itemPage.append((page, item))
            filled += 1
            if filled == per { page += 1; filled = 0 }
        }
        let decorationPage = decorations.map { (max(0, $0.layout.page ?? 0), $0) }

        let lastPage = max(itemPage.map(\.0).max() ?? 0, decorationPage.map(\.0).max() ?? 0)
        return (0...lastPage).map { index in
            ArchivePage(index: index,
                        items: itemPage.filter { $0.0 == index }.map(\.1).sorted { $0.sortOrder < $1.sortOrder },
                        decorations: decorationPage.filter { $0.0 == index }.map(\.1).sorted { $0.zOrder < $1.zOrder })
        }
    }

    /// 몇 번째 쪽에 이 항목이 있는지
    static func pageIndex(of itemId: Int64, in pages: [ArchivePage]) -> Int? {
        pages.first { page in page.items.contains { $0.itemId == itemId } }?.index
    }
}

// MARK: - 자유 배치 (폴라로이드 · 스크랩북)

/// 테마 디자인의 사진 자리. 서버 기본 배치(layout 없이 담긴 것)는 겹쳐 쌓기만 해서
/// 그대로 그리지 않고 쪽 안 순번에 맞는 자리에 놓아요. 꾸미기(7단계)에서 옮기면 진짜 layout이 저장돼요
nonisolated enum ArchiveSlots {
    /// 서버 기본 배치인지 — x 0.1 · 폭 0.8 · 높이 0.3 · 회전 0 (y · page는 순번에 따라 달라요)
    static func isServerDefault(_ layout: ArchiveLayout) -> Bool {
        abs(layout.x - 0.1) < 0.0001 && abs(layout.width - 0.8) < 0.0001
            && abs(layout.height - 0.3) < 0.0001 && layout.rotation == 0
    }

    /// 그릴 자리 — 서버 기본값이면 쪽 안 순번에 맞는 디자인 자리
    static func placed(_ item: ArchiveItem, at indexInPage: Int, theme: ArchiveTheme) -> ArchiveLayout {
        guard isServerDefault(item.layout) else { return item.layout }
        return slot(theme, at: indexInPage)
    }

    /// 테마의 n번째 자리 (쪽 번호 없음)
    static func slot(_ theme: ArchiveTheme, at index: Int) -> ArchiveLayout {
        let slots: [ArchiveLayout] = switch theme {
        case .book: book
        case .album: album
        case .polaroid: polaroid
        case .scrapbook: scrapbook
        }
        return slots[index % slots.count]
    }

    /// 새로 담을 사진들의 배치 — 마지막 쪽에 자리가 남았으면 거기부터, 다 차면 다음 쪽
    static func newLayouts(count: Int, theme: ArchiveTheme, pages: [ArchivePage]) -> [ArchiveLayout] {
        let per = ArchivePaging.perPage(theme)
        let lastWithItems = pages.last { !$0.items.isEmpty }
        var page = lastWithItems?.index ?? 0
        var used = lastWithItems?.items.count ?? 0
        if used >= per { page += 1; used = 0 }
        return (0..<count).map { offset in
            let position = used + offset
            var layout = slot(theme, at: position % per)
            layout.page = page + position / per
            return layout
        }
    }

    /// 읽는 순서대로 테마 장수씩 쪽을 나누고 디자인 자리에 놓음 (자동 배치 · 테마 바꾸기)
    static func repacked(_ list: [ArchiveItem], theme: ArchiveTheme) -> [ArchiveItem] {
        let per = ArchivePaging.perPage(theme)
        return list.enumerated().map { index, item in
            var copy = item
            var layout = slot(theme, at: index % per)
            layout.page = min(index / per, ArchiveLayoutLimit.maxPage)
            copy.layout = layout
            copy.sortOrder = index + 1
            return copy
        }
    }

    /// 책 1자리 — 쪽 위쪽 사진 (BookPage 디자인)
    static let book: [ArchiveLayout] = [
        slot(x: 40, y: 56, width: 294, height: 220, rotation: 0),
    ]

    /// 앨범 4자리 — 2 × 2 포켓 (AlbumPage 디자인)
    static let album: [ArchiveLayout] = [
        slot(x: 34, y: 30, width: 152, height: 160, rotation: 0),
        slot(x: 196, y: 30, width: 152, height: 160, rotation: 0),
        slot(x: 34, y: 200, width: 152, height: 160, rotation: 0),
        slot(x: 196, y: 200, width: 152, height: 160, rotation: 0),
    ]

    /// 폴라로이드 5자리 (ArchivePolaroid 디자인, 쪽 362 × 440). 높이는 틀 비율(102:120)로 그려서 참고값
    static let polaroid: [ArchiveLayout] = [
        slot(x: 14, y: 30, width: 108, rotation: -5, framed: true),
        slot(x: 127, y: 40, width: 108, rotation: 2, framed: true),
        slot(x: 240, y: 28, width: 108, rotation: 6, framed: true),
        slot(x: 44, y: 238, width: 118, rotation: 4, framed: true),
        slot(x: 196, y: 240, width: 118, rotation: -4, framed: true),
    ]

    /// 스크랩북 4자리 (ArchiveScrapbook 디자인). 높이 = 테두리 포함 사진 높이
    static let scrapbook: [ArchiveLayout] = [
        slot(x: 18, y: 22, width: 170, height: 128, rotation: -4),
        slot(x: 204, y: 40, width: 140, height: 116, rotation: 5),
        slot(x: 30, y: 226, width: 138, height: 104, rotation: 3),
        slot(x: 194, y: 238, width: 152, height: 106, rotation: -3),
    ]

    private static func slot(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat? = nil,
                             rotation: Double, framed: Bool = false) -> ArchiveLayout {
        let w = ArchivePaging.designWidth
        let h = w / ArchivePaging.pageAspect
        let boxHeight = height ?? (framed ? width / PolaroidFrame.aspectRatio : width)
        return ArchiveLayout(x: Double(x / w), y: Double(y / h), width: Double(width / w),
                             height: Double(boxHeight / h), rotation: rotation)
    }
}

// MARK: - 표시 문구

nonisolated enum ArchiveDetailText {
    /// "2026.12.19 – 12.20 · 사진 촬영일 기준 · 사진 14 · 영상 2"
    static func subtitle(start: DateOnly?, end: DateOnly?, items: [ArchiveItem]) -> String {
        let photos = items.filter { $0.media.type == .image }.count
        let videos = items.count - photos
        var parts: [String] = []
        if let period = ArchiveFormatting.period(start, end) { parts += [period, "사진 촬영일 기준"] }
        parts.append("사진 \(photos)")
        if videos > 0 { parts.append("영상 \(videos)") }
        return parts.joined(separator: " · ")
    }

    /// 책 쪽 머리 — "12월 19일 토요일"
    static func bookDate(_ date: Date?) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = APIDateCoding.timeZone
        formatter.dateFormat = "M월 d일 EEEE"
        return formatter.string(from: date)
    }

    /// 앨범 쪽 머리 — "1일차 · 01.10". 촬영일이 없으면 "3쪽"
    static func albumTab(page: ArchivePage, start: DateOnly?) -> String {
        guard let taken = page.items.compactMap(\.media.takenAt).min(), let start else {
            return "\(page.index + 1)쪽"
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = APIDateCoding.timeZone
        let day = DateOnly(taken)
        let days = calendar.dateComponents([.day], from: start.startOfDay(), to: day.startOfDay()).day ?? 0
        return String(format: "%d일차 · %02d.%02d", max(0, days) + 1, day.month, day.day)
    }

    /// 영상 길이 "0:42"
    static func duration(_ ms: Int?) -> String? {
        guard let ms, ms > 0 else { return nil }
        let seconds = Int((Double(ms) / 1000).rounded())
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
