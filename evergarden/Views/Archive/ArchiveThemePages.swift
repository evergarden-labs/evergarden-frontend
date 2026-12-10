//
//  ArchiveThemePages.swift
//  evergarden
//
//  아카이브 한 쪽 그리기 — 테마마다 모양이 달라요 (ArchiveDetail · ArchiveAlbum · ArchivePolaroid · ArchiveScrapbook 디자인)
//  - 책: 한 쪽에 사진 1장 + 손글씨 캡션, 줄 노트 · 사진 모서리 · 책갈피
//  - 앨범: 2 × 2 칸, 비닐 포켓 · 바인더 링 · 날짜 탭
//  - 폴라로이드: 자유 배치, 고른 틀 · 집게
//  - 스크랩북: 자유 배치, 테이프 · 찢은 종이 캡션
//  붙인 스티커는 테마와 상관없이 사진 위에 그려요.
//
//  크기는 디자인 쪽 폭(362)을 기준으로 실제 폭에 맞춰 비례해서 키우고 줄여요(scale).
//
import AVFoundation
import SwiftUI

/// 한 쪽 — 테마에 맞는 모양을 골라 그림
struct ArchivePageView: View {
    let page: ArchivePage
    let pageCount: Int
    let theme: ArchiveTheme
    let designKey: String
    let startDate: DateOnly?
    /// 꾸미기에서 고른 사진 — 점선으로 표시
    var selectedId: Int64? = nil
    /// 꾸미기의 자유 배치 — 배경만 그리고 사진 · 스티커는 꾸미기 화면이 직접 그려요
    var backgroundOnly = false
    var onOpen: (ArchiveItem) -> Void

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = size.width / ArchivePaging.designWidth
            ZStack(alignment: .topLeading) {
                switch theme {
                case .book:
                    BookPage(page: page, scale: scale, selectedId: selectedId, onOpen: onOpen)
                case .album:
                    AlbumPage(page: page, cover: ArchiveCover(designKey: designKey), startDate: startDate,
                              scale: scale, selectedId: selectedId, onOpen: onOpen)
                case .polaroid:
                    PolaroidPage(page: backgroundOnly ? page.withoutItems : page, frame: PolaroidFrame(designKey: designKey),
                                 size: size, scale: scale, showsEmptyText: !backgroundOnly, onOpen: onOpen)
                case .scrapbook:
                    ScrapbookPage(page: backgroundOnly ? page.withoutItems : page, tape: ScrapTape(designKey: designKey),
                                  size: size, scale: scale, showsEmptyText: !backgroundOnly, onOpen: onOpen)
                }
                if !backgroundOnly {
                    StickerLayer(decorations: page.decorations, size: size)
                }
            }
            .frame(width: size.width, height: size.height)
        }
        .aspectRatio(ArchivePaging.pageAspect, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(page.index + 1)쪽, 전체 \(pageCount)쪽")
    }
}

// MARK: - 책

private struct BookPage: View {
    let page: ArchivePage
    let scale: CGFloat
    var selectedId: Int64?
    var onOpen: (ArchiveItem) -> Void

    private let ink = Color(hex: "#2E1D12")

    var body: some View {
        let item = page.items.first
        ZStack(alignment: .topLeading) {
            // 쪽 옆면 (종이 겹)
            HStack(spacing: 0) {
                Spacer()
                Rectangle()
                    .fill(Color(hex: "#FFFBF2"))
                    .overlay(
                        HStack(spacing: 1 * scale) {
                            ForEach(0..<3, id: \.self) { _ in Rectangle().fill(Color(hex: "#D7C6AF")).frame(width: 1) }
                        }
                    )
                    .frame(width: 10 * scale)
                    .overlay(UnevenRoundedRectangle(bottomTrailingRadius: 8 * scale, topTrailingRadius: 8 * scale)
                        .stroke(ink, lineWidth: 2))
                    .padding(.vertical, 6 * scale)
            }

            // 종이
            VStack(alignment: .leading, spacing: 10 * scale) {
                if let date = ArchiveDetailText.bookDate(item?.media.takenAt) {
                    Text(date)
                        .font(.egHandwriting(24 * scale, bold: true))
                        .foregroundStyle(Color(hex: "#5A3E2B"))
                }
                if let item {
                    Button { onOpen(item) } label: {
                        ArchiveMediaThumb(media: item.media)
                            .frame(height: photoHeight(item))
                            .overlay(Rectangle().stroke(ink, lineWidth: 2))
                            .overlay { PhotoCorners(size: 14 * scale) }
                            .overlay { if item.itemId == selectedId { SelectionOutline(inset: -6) } }
                            .overlay(alignment: .topTrailing) {
                                if item.isCover { CoverBadge(scale: scale).padding(8 * scale) }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.caption ?? (item.media.type == .video ? "영상" : "사진"))
                    .padding(.top, 4 * scale)

                    if let caption = item.caption {
                        Text(caption)
                            .font(.egHandwriting(20 * scale))
                            .lineSpacing(6 * scale)
                            .foregroundStyle(Color(hex: "#3B2A1E"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    EmptyPageText(scale: scale, dark: false)
                }
                Spacer(minLength: 0)
                Text("— \(page.index + 1) —")
                    .font(.egHandwriting(17 * scale))
                    .foregroundStyle(Color(hex: "#8C7360"))
                    .frame(maxWidth: .infinity)
            }
            .padding(EdgeInsets(top: 16 * scale, leading: 40 * scale, bottom: 14 * scale, trailing: 20 * scale))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(LinedPaper(scale: scale))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 4 * scale, bottomLeadingRadius: 4 * scale,
                                              bottomTrailingRadius: 10 * scale, topTrailingRadius: 10 * scale))
            .overlay(UnevenRoundedRectangle(topLeadingRadius: 4 * scale, bottomLeadingRadius: 4 * scale,
                                            bottomTrailingRadius: 10 * scale, topTrailingRadius: 10 * scale)
                .stroke(ink, lineWidth: 3))
            .overlay(alignment: .topTrailing) { Bookmark().fill(Color(hex: "#C2554B"))
                    .frame(width: 16 * scale, height: 74 * scale).offset(x: -44 * scale, y: -6 * scale) }
            .overlay(alignment: .bottomTrailing) { DogEar(scale: scale) }
            .background(UnevenRoundedRectangle(topLeadingRadius: 4 * scale, bottomLeadingRadius: 4 * scale,
                                               bottomTrailingRadius: 10 * scale, topTrailingRadius: 10 * scale)
                .fill(Color(hex: "#4A2F1E")).offset(y: 5))
            .padding(.trailing, 8 * scale)
        }
    }

    /// 사진 비율을 살리되 쪽을 넘지 않게
    private func photoHeight(_ item: ArchiveItem) -> CGFloat {
        let width = (ArchivePaging.designWidth - 8 - 60) * scale
        guard let ratio = item.media.aspectRatio else { return 176 * scale }
        return min(max(width / ratio, 150 * scale), 230 * scale)
    }
}

/// 줄 노트 + 왼쪽 묶음 여백
private struct LinedPaper: View {
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#FFFBF2")))
            let gap = 28 * scale
            var y = 6 * scale + gap - 1
            while y < size.height {
                context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color(hex: "#EEE3CF")))
                y += gap
            }
            context.fill(Path(CGRect(x: 0, y: 0, width: 20 * scale, height: size.height)), with: .color(Color(hex: "#EFE3CF")))
            context.fill(Path(CGRect(x: 20 * scale, y: 0, width: 2 * scale, height: size.height)), with: .color(Color(hex: "#D7C6AF")))
        }
        .accessibilityHidden(true)
    }
}

/// 사진 네 귀퉁이 — prop_corner(오른쪽 위 기준)를 돌려서
private struct PhotoCorners: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            corner(.topTrailing, 0)
            corner(.bottomTrailing, 90)
            corner(.bottomLeading, 180)
            corner(.topLeading, 270)
        }
        .accessibilityHidden(true)
    }

    private func corner(_ alignment: Alignment, _ degrees: Double) -> some View {
        PixelArt(ArchiveProp.corner.imageName)
            .frame(width: size, height: size)
            .rotationEffect(.degrees(degrees))
            .offset(x: alignment.horizontal == .leading ? -4 : 4, y: alignment.vertical == .top ? -4 : 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}

/// 책갈피 끈 (아래가 V자로 파임)
private struct Bookmark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.82))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 오른쪽 아래 접힌 귀
private struct DogEar: View {
    let scale: CGFloat

    var body: some View {
        let side = 34 * scale
        ZStack {
            Path { path in
                path.move(to: CGPoint(x: side, y: 0))
                path.addLine(to: CGPoint(x: side, y: side))
                path.addLine(to: CGPoint(x: 0, y: side))
                path.closeSubpath()
            }
            .fill(Color(hex: "#E5D6BF"))
            Path { path in
                path.move(to: CGPoint(x: 0, y: side))
                path.addLine(to: CGPoint(x: side, y: 0))
            }
            .stroke(Color(hex: "#D7C6AF"), lineWidth: 2)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}

// MARK: - 앨범

private struct AlbumPage: View {
    let page: ArchivePage
    let cover: ArchiveCover
    let startDate: DateOnly?
    let scale: CGFloat
    var selectedId: Int64?
    var onOpen: (ArchiveItem) -> Void

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 4 * scale, bottomLeadingRadius: 4 * scale,
                                           bottomTrailingRadius: 12 * scale, topTrailingRadius: 12 * scale)
        let captionInk = cover.hasDarkPage ? Color(hex: "#E8DCC8") : Color(hex: "#6B5240")
        VStack(alignment: .leading, spacing: 10 * scale) {
            Text(ArchiveDetailText.albumTab(page: page, start: startDate))
                .font(.egBody(12 * scale, .bold))
                .foregroundStyle(Color(hex: "#FFF1DC"))
                .padding(.horizontal, 10 * scale)
                .padding(.vertical, 3 * scale)
                .background(UnevenRoundedRectangle(bottomLeadingRadius: 8 * scale, bottomTrailingRadius: 8 * scale)
                    .fill(cover.headerColor))
                .shadow(color: Color(hex: "#2E1D12").opacity(0.25), radius: 0, y: 2)
                .padding(.top, -12 * scale)

            if page.items.isEmpty {
                EmptyPageText(scale: scale, dark: cover.hasDarkPage)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10 * scale), GridItem(.flexible(), spacing: 10 * scale)],
                          spacing: 10 * scale) {
                    ForEach(page.items) { item in
                        Button { onOpen(item) } label: {
                            VStack(spacing: 5 * scale) {
                                ArchiveMediaThumb(media: item.media)
                                    .frame(height: 128 * scale)
                                    .clipShape(RoundedRectangle(cornerRadius: 2 * scale))
                                    .overlay(VinylShine().clipShape(RoundedRectangle(cornerRadius: 4 * scale)))
                                    .overlay(RoundedRectangle(cornerRadius: 4 * scale).stroke(.white.opacity(0.75), lineWidth: 2))
                                    .padding(5 * scale)
                                    .background(RoundedRectangle(cornerRadius: 6 * scale).fill(.white.opacity(0.28)))
                                    .overlay(RoundedRectangle(cornerRadius: 6 * scale).stroke(Color(hex: "#2E1D12").opacity(0.18), lineWidth: 1))
                                    .overlay { if item.itemId == selectedId { SelectionOutline(inset: -3) } }
                                    .overlay(alignment: .topTrailing) {
                                        if item.isCover { CoverBadge(scale: scale).offset(x: 6 * scale, y: -8 * scale) }
                                    }
                                Text(item.caption ?? " ")
                                    .font(.egBody(11 * scale, .bold))
                                    .foregroundStyle(captionInk)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.caption ?? (item.media.type == .video ? "영상" : "사진"))
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 12 * scale, leading: 34 * scale, bottom: 12 * scale, trailing: 14 * scale))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cover.pageColor)
        .archiveTiled(cover.paperImageName)
        .clipShape(shape)
        .overlay(alignment: .leading) { BinderRings(scale: scale) }
        .overlay(shape.stroke(Color(hex: "#2E1D12"), lineWidth: 3))
        .background(shape.fill(Color(hex: "#6B4429")).offset(y: 5))
    }
}

/// 비닐 포켓 반사광
private struct VinylShine: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: .white.opacity(0.38), location: 0), .init(color: .white.opacity(0.38), location: 0.16),
            .init(color: .clear, location: 0.16), .init(color: .clear, location: 0.58),
            .init(color: .white.opacity(0.2), location: 0.58), .init(color: .white.opacity(0.2), location: 0.64),
            .init(color: .clear, location: 0.64),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// 왼쪽 바인더 링 4개
private struct BinderRings: View {
    let scale: CGFloat

    var body: some View {
        VStack {
            ForEach(0..<4, id: \.self) { _ in
                Spacer()
                ZStack(alignment: .leading) {
                    Capsule()
                        .stroke(Color(hex: "#D8D2C6"), lineWidth: 3 * scale)
                        .frame(width: 30 * scale, height: 14 * scale)
                        .offset(x: -15 * scale)
                    Circle()
                        .fill(Color(hex: "#6B4429"))
                        .frame(width: 12 * scale, height: 12 * scale)
                }
                .padding(.leading, 9 * scale)
                Spacer()
            }
        }
        .padding(.vertical, 30 * scale)
        .accessibilityHidden(true)
    }
}

// MARK: - 폴라로이드

private struct PolaroidPage: View {
    let page: ArchivePage
    let frame: PolaroidFrame
    let size: CGSize
    let scale: CGFloat
    var showsEmptyText = true
    var onOpen: (ArchiveItem) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14 * scale, style: .continuous)
        ZStack(alignment: .topLeading) {
            Color(hex: "#F5F1EA")
            if page.items.isEmpty, showsEmptyText {
                EmptyPageText(scale: scale, dark: false).padding(24 * scale)
            }
            ForEach(Array(page.items.enumerated()), id: \.element.id) { index, item in
                let layout = ArchiveSlots.placed(item, at: index, theme: .polaroid)
                let width = layout.width * size.width
                Button { onOpen(item) } label: {
                    PolaroidCard(item: item, frame: frame, width: width, scale: scale)
                }
                .buttonStyle(.plain)
                .rotationEffect(.degrees(layout.rotation))
                .offset(x: layout.x * size.width, y: layout.y * size.height)
                .accessibilityLabel(item.caption ?? (item.media.type == .video ? "영상" : "사진"))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .archiveTiled(ArchiveBackdrop.wall.imageName)
        .clipShape(shape)
        .overlay(shape.stroke(Color(hex: "#D9CFBF"), lineWidth: 3))
        .background(shape.fill(Color(hex: "#CDBFA9")).offset(y: 5))
    }
}

/// 고른 틀 그림 안에 사진, 아래 여백에 캡션, 위에 집게 (꾸미기에서도 씀)
struct PolaroidCard: View {
    let item: ArchiveItem
    let frame: PolaroidFrame
    let width: CGFloat
    let scale: CGFloat

    var body: some View {
        let height = width / PolaroidFrame.aspectRatio
        let hole = PolaroidFrame.photoHole
        ZStack(alignment: .topLeading) {
            ArchiveMediaThumb(media: item.media)
                .frame(width: width * hole.width, height: height * hole.height)
                .offset(x: width * hole.minX, y: height * hole.minY)
            PixelArt(frame.imageName).frame(width: width, height: height)
            Text(item.caption ?? "")
                .font(.egDisplay(13 * scale))
                .foregroundStyle(Color(hex: "#4A3426"))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: width - 10 * scale, height: height * (1 - hole.maxY))
                .offset(x: 5 * scale, y: height * hole.maxY)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .shadow(color: Color(red: 60 / 255, green: 45 / 255, blue: 30 / 255).opacity(0.18), radius: 5, y: 6)
        .overlay(alignment: .top) {
            PixelArt(ArchiveProp.clip.imageName)
                .frame(width: 12 * scale, height: 24 * scale)
                .offset(y: -12 * scale)
        }
        .overlay(alignment: .topTrailing) {
            if item.isCover { CoverBadge(scale: scale).offset(x: 8 * scale, y: -8 * scale) }
        }
    }
}

// MARK: - 스크랩북

private struct ScrapbookPage: View {
    let page: ArchivePage
    let tape: ScrapTape
    let size: CGSize
    let scale: CGFloat
    var showsEmptyText = true
    var onOpen: (ArchiveItem) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10 * scale, style: .continuous)
        ZStack(alignment: .topLeading) {
            Color(hex: "#CFA270")
            if page.items.isEmpty, showsEmptyText {
                EmptyPageText(scale: scale, dark: false).padding(24 * scale)
            }
            ForEach(Array(page.items.enumerated()), id: \.element.id) { index, item in
                let layout = ArchiveSlots.placed(item, at: index, theme: .scrapbook)
                Button { onOpen(item) } label: {
                    ScrapCard(item: item, tape: tape, width: layout.width * size.width,
                              photoHeight: layout.height * size.height, scale: scale)
                }
                .buttonStyle(.plain)
                .rotationEffect(.degrees(layout.rotation))
                .offset(x: layout.x * size.width, y: layout.y * size.height)
                .accessibilityLabel(item.caption ?? (item.media.type == .video ? "영상" : "사진"))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .archiveTiled(ArchiveBackdrop.cork.imageName)
        .clipShape(shape)
        .overlay(shape.stroke(Color(hex: "#4A2F1E"), lineWidth: 3))
        .background(shape.fill(Color(hex: "#4A2F1E")).offset(y: 5))
    }
}

/// 흰 테두리 사진 + 테이프 + 찢은 종이 캡션 (꾸미기에서도 씀)
struct ScrapCard: View {
    let item: ArchiveItem
    let tape: ScrapTape
    let width: CGFloat
    let photoHeight: CGFloat
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ArchiveMediaThumb(media: item.media)
                .frame(width: width - 8 * scale, height: max(photoHeight - 8 * scale, 20))
                .padding(4 * scale)
                .background(Color(hex: "#FFFDF8"))
                .shadow(color: Color(hex: "#2E1D12").opacity(0.3), radius: 0, y: 3)
                .overlay(alignment: .top) {
                    PixelArt(tape.imageName, contentMode: .fill)
                        .frame(width: 52 * scale, height: 16 * scale)
                        .opacity(0.95)
                        .rotationEffect(.degrees(-4))
                        .offset(y: -10 * scale)
                }
                .overlay(alignment: .topTrailing) {
                    if item.isCover { CoverBadge(scale: scale).offset(x: 8 * scale, y: -8 * scale) }
                }
            if let caption = item.caption {
                Text(caption)
                    .font(.egDisplay(13 * scale))
                    .foregroundStyle(Color(hex: "#4A3426"))
                    .lineLimit(1)
                    .padding(EdgeInsets(top: 5 * scale, leading: 10 * scale, bottom: 6 * scale, trailing: 10 * scale))
                    .background(TornPaper().fill(Color(hex: "#FFFDF8")))
                    .shadow(color: Color(hex: "#2E1D12").opacity(0.2), radius: 0, y: 2)
                    .rotationEffect(.degrees(-2))
                    .padding(.leading, 10 * scale)
                    .padding(.top, -6 * scale)
                    .frame(maxWidth: width, alignment: .leading)
            }
        }
        .frame(width: width, alignment: .leading)
    }
}

/// 윗변이 들쭉날쭉한 종이 조각
private struct TornPaper: Shape {
    func path(in rect: CGRect) -> Path {
        let teeth: [(CGFloat, CGFloat)] = [(0, 0.08), (0.06, 0), (0.14, 0.06), (0.24, 0), (0.36, 0.05), (0.5, 0),
                                           (0.62, 0.06), (0.76, 0), (0.88, 0.05), (1, 0)]
        var path = Path()
        for (index, tooth) in teeth.enumerated() {
            let point = CGPoint(x: rect.minX + rect.width * tooth.0, y: rect.minY + rect.height * tooth.1)
            index == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - 공통

/// 대표 사진 표시
private struct CoverBadge: View {
    let scale: CGFloat

    var body: some View {
        Text("대표")
            .font(.egBody(10 * scale, .bold))
            .foregroundStyle(Color(hex: "#3B2A1E"))
            .padding(.horizontal, 6 * scale)
            .padding(.vertical, 1 * scale)
            .background(Capsule().fill(Color(hex: "#F9D58C")))
            .overlay(Capsule().stroke(Color(hex: "#5A3E2B"), lineWidth: 2))
            .accessibilityLabel("대표 사진")
    }
}

/// 꾸미기에서 고른 사진 표시 — 빨간 점선
struct SelectionOutline: View {
    var inset: CGFloat = -4

    var body: some View {
        Rectangle()
            .strokeBorder(Color(hex: "#C2554B"), style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
            .padding(inset)
            .allowsHitTesting(false)
            // 꾸미기에서 고른 사진 자리 — 그 옆에 작은 도구 줄을 붙여요
            .anchorPreference(key: SelectedItemBoundsKey.self, value: .bounds) { $0 }
    }
}

/// 꾸미기에서 고른 사진이 쪽 위 어디에 있는지
struct SelectedItemBoundsKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// 빈 쪽 안내
private struct EmptyPageText: View {
    let scale: CGFloat
    let dark: Bool

    var body: some View {
        VStack(spacing: 6 * scale) {
            Text("아직 사진이 없어요")
                .font(.egDisplay(18 * scale))
            Text("'꾸미기'에서 첫 사진을 담아 보세요")
                .font(.egBody(12 * scale))
        }
        .foregroundStyle(dark ? Color(hex: "#E8DCC8") : Color(hex: "#8C7360"))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, minHeight: 200 * scale)
    }
}

/// 붙인 스티커 — 항상 사진 위, zOrder 순서 (꾸미기에서도 씀)
struct StickerLayer: View {
    let decorations: [ArchiveDecoration]
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(decorations) { decoration in
                if let sticker = decoration.sticker {
                    let layout = decoration.layout
                    PixelArt(sticker.imageName)
                        .frame(width: layout.width * size.width, height: layout.height * size.height)
                        .rotationEffect(.degrees(layout.rotation))
                        .shadow(color: Color(hex: "#2E1D12").opacity(0.25), radius: 0, y: 2)
                        .offset(x: layout.x * size.width, y: layout.y * size.height)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 사진 · 영상 칸

/// 주어진 칸을 꽉 채워 그리고 잘라요. 영상은 첫 장면 + 재생 표시 + 길이
struct ArchiveMediaThumb: View {
    let media: Media

    var body: some View {
        Color.clear
            .overlay {
                if media.type == .video {
                    VideoFrameThumb(media: media)
                } else {
                    AsyncImage(url: media.previewUrl) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else if phase.error != nil {
                            Color.EG.surfaceMuted.overlay {
                                Image(systemName: "photo").foregroundStyle(Color.EG.lineDashed)
                            }
                        } else {
                            Color.EG.surfaceMuted
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// 서버가 영상 썸네일을 만들지 않아서(ADR-052) 앱이 첫 장면을 뽑아 그려요
private struct VideoFrameThumb: View {
    let media: Media
    @State private var frame: UIImage?

    var body: some View {
        ZStack {
            Color(hex: "#3B2A1E")
            if let frame {
                Image(uiImage: frame).resizable().scaledToFill()
            }
            Image(systemName: "play.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color(hex: "#FFF1DC"))
                .padding(10)
                .background(Circle().fill(.black.opacity(0.35)))
        }
        .overlay(alignment: .bottomTrailing) {
            if let duration = ArchiveDetailText.duration(media.durationMs) {
                Text(duration)
                    .font(.egBody(11, .bold))
                    .foregroundStyle(Color(hex: "#FFF1DC"))
                    .shadow(color: .black.opacity(0.5), radius: 1)
                    .padding(.trailing, 6)
                    .padding(.bottom, 5)
            }
        }
        .task(id: media.mediaId) {
            frame = await VideoFrameCache.shared.frame(for: media)
        }
    }
}

/// 영상 첫 장면 모음 — 주소는 매번 바뀌어서 mediaId로 기억해요
actor VideoFrameCache {
    static let shared = VideoFrameCache()
    private var frames: [Int64: UIImage] = [:]

    func frame(for media: Media) async -> UIImage? {
        if let cached = frames[media.mediaId] { return cached }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: media.url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 600, height: 600)
        guard let (image, _) = try? await generator.image(at: .zero) else { return nil }
        let frame = UIImage(cgImage: image)
        frames[media.mediaId] = frame
        return frame
    }
}

extension ArchivePage {
    /// 배경만 그릴 때
    var withoutItems: ArchivePage { ArchivePage(index: index, items: [], decorations: []) }
    /// 꾸미기 — 스티커는 위 층에서 따로 그려요
    var withoutDecorations: ArchivePage { ArchivePage(index: index, items: items, decorations: []) }
}
