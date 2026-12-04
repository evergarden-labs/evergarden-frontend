//
//  ArchiveArt.swift
//  evergarden
//
//  아카이브 픽셀 그림 — 디자인 캔버스 '아카이브 픽셀 에셋 · 기본 세트'
//  - 서버에는 키만 저장돼요(design_key / sticker_key — ADR-071, ADR-072). 그림은 앱에 내장하고 키로 찾아요.
//  - 서버는 키의 접두사만 검사해요. 그래서 이 앱이 모르는 키(새 버전 앱에서 추가된 그림)가 올 수 있어요.
//    그럴 땐 같은 종류의 기본 그림으로 보여줘요. 받은 키는 그대로 두고 바꾸지 않아요.
//  - 그림은 1px = 화면 3pt로 그려져 있어요. 반드시 `.interpolation(.none)`으로 키워야 또렷해요 → `PixelArt` 사용
//
//  자산 이름 (Assets.xcassets/Archive)
//    표지 cover_* · 책등 spine_* · 앨범 속지 paper_* (표지와 짝, 48pt 반복)
//    폴라로이드 틀 polaroid_* · 테이프 tape_* · 스티커 st_* / flag_*
//    자동 소품 prop_* (서버 저장 없음) · 테마 배경 bg_archive_* (96pt 반복, 서버 저장 없음)
//
import SwiftUI

// MARK: - 표지 (책 · 앨범 공통) — cover_

/// 책은 표지 + 같은 색 책등, 앨범은 앞표지 + 속지 무늬. 표지 색은 상세 화면 머리띠 색이 돼요.
nonisolated enum ArchiveCover: String, CaseIterable, Identifiable {
    case forest = "cover_forest"
    case sea = "cover_sea"
    case sunset = "cover_sunset"
    case blossom = "cover_blossom"
    case night = "cover_night"
    case tangerine = "cover_tangerine"
    case maple = "cover_maple"
    case snow = "cover_snow"

    static let keyPrefix = "cover_"

    /// 모르는 키는 숲 표지로 보여줘요
    init(designKey: String?) {
        self = designKey.flatMap(Self.init(rawValue:)) ?? .forest
    }

    var id: String { rawValue }
    var designKey: String { rawValue }

    var name: String {
        switch self {
        case .forest: "숲"
        case .sea: "바다"
        case .sunset: "노을"
        case .blossom: "벚꽃"
        case .night: "밤하늘"
        case .tangerine: "귤밭"
        case .maple: "단풍"
        case .snow: "눈꽃"
        }
    }

    private var suffix: String { String(rawValue.dropFirst(Self.keyPrefix.count)) }

    /// 앞표지 120×156
    var imageName: String { rawValue }
    /// 책등 36×138 — 책장 목록에서 제목을 얹어요
    var spineImageName: String { "spine_\(suffix)" }
    /// 앨범 속지 48×48 반복 무늬
    var paperImageName: String { "paper_\(suffix)" }

    /// 표지 바탕색 — 상세 화면 머리띠
    var color: Color {
        switch self {
        case .forest: Color(hex: "#5F8B57")
        case .sea: Color(hex: "#3C6F9C")
        case .sunset: Color(hex: "#E18860")
        case .blossom: Color(hex: "#EBACB5")
        case .night: Color(hex: "#3A406A")
        case .tangerine: Color(hex: "#EEB74F")
        case .maple: Color(hex: "#AE4F3C")
        case .snow: Color(hex: "#AEC4D3")
        }
    }

    /// 표지 색 위 글자색 — 밝은 표지(벚꽃 · 귤밭 · 눈꽃)는 진한 글씨
    var textColor: Color {
        switch self {
        case .blossom, .tangerine, .snow: .EG.textTitle
        default: .EG.textOnDark
        }
    }
}

// MARK: - 폴라로이드 틀 — polaroid_

/// 102×120 · 가운데 사진 자리는 투명
nonisolated enum PolaroidFrame: String, CaseIterable, Identifiable {
    case white = "polaroid_white"
    case cream = "polaroid_cream"
    case mint = "polaroid_mint"

    static let keyPrefix = "polaroid_"

    init(designKey: String?) {
        self = designKey.flatMap(Self.init(rawValue:)) ?? .white
    }

    var id: String { rawValue }
    var designKey: String { rawValue }
    var imageName: String { rawValue }

    /// 틀 그림(102×120)에서 사진이 들어갈 투명한 자리 — 틀 크기에 대한 비율
    static let photoHole = CGRect(x: 9.0 / 102, y: 9.0 / 120, width: 84.0 / 102, height: 84.0 / 120)
    /// 틀 그림의 가로 ÷ 세로
    static let aspectRatio: CGFloat = 102.0 / 120

    var name: String {
        switch self {
        case .white: "하양"
        case .cream: "크림"
        case .mint: "민트"
        }
    }
}

// MARK: - 스크랩북 테이프 — tape_

/// 60×15
nonisolated enum ScrapTape: String, CaseIterable, Identifiable {
    case pink = "tape_pink"
    case mint = "tape_mint"
    case yellow = "tape_yellow"
    case blue = "tape_blue"

    static let keyPrefix = "tape_"

    init(designKey: String?) {
        self = designKey.flatMap(Self.init(rawValue:)) ?? .pink
    }

    var id: String { rawValue }
    var designKey: String { rawValue }
    var imageName: String { rawValue }

    var name: String {
        switch self {
        case .pink: "분홍"
        case .mint: "민트"
        case .yellow: "노랑"
        case .blue: "하늘"
        }
    }
}

// MARK: - 스티커 — sticker_key (ARCH-19/20)

/// 사용자가 직접 붙이는 스티커. 모르는 키는 `init?(stickerKey:)`가 nil → 그리지 않고 건너뛰어요.
nonisolated enum ArchiveSticker: String, CaseIterable, Identifiable {
    case heart = "st_heart"
    case star = "st_star"
    case flower = "st_flower"
    case leaf = "st_leaf"
    case flagRed = "flag_red"
    case flagYellow = "flag_yellow"
    case flagGreen = "flag_green"
    case flagBlue = "flag_blue"

    init?(stickerKey: String) {
        self.init(rawValue: stickerKey)
    }

    var id: String { rawValue }
    var stickerKey: String { rawValue }
    var imageName: String { rawValue }

    var name: String {
        switch self {
        case .heart: "하트"
        case .star: "별"
        case .flower: "꽃"
        case .leaf: "잎"
        case .flagRed: "깃발 빨강"
        case .flagYellow: "깃발 노랑"
        case .flagGreen: "깃발 초록"
        case .flagBlue: "깃발 파랑"
        }
    }

    /// 그림 원래 크기(pt) — 처음 붙일 때 이 크기로 놓아요
    var naturalSize: CGSize {
        switch self {
        case .heart, .star: CGSize(width: 21, height: 18)
        case .flower: CGSize(width: 21, height: 15)
        case .leaf: CGSize(width: 15, height: 15)
        case .flagRed, .flagYellow, .flagGreen, .flagBlue: CGSize(width: 21, height: 12)
        }
    }
}

// MARK: - 자동 소품 · 테마 배경 (서버 저장 없음)

/// 테마가 알아서 붙이는 소품
nonisolated enum ArchiveProp: String {
    /// 집게 12×24 — 폴라로이드 줄
    case clip = "prop_clip"
    /// 압정 18×21 — 스크랩북
    case pin = "prop_pin"
    /// 사진 모서리 18×18 — 앨범 (오른쪽 위 기준, 돌려서 네 귀퉁이에)
    case corner = "prop_corner"

    var imageName: String { rawValue }
}

/// 테마별 바탕 무늬 96×96 반복
nonisolated enum ArchiveBackdrop: String {
    /// 나무 책장 — 책 · 앨범
    case shelf = "bg_archive_shelf"
    /// 벽 — 폴라로이드
    case wall = "bg_archive_wall"
    /// 코르크 — 스크랩북
    case cork = "bg_archive_cork"
    /// 리넨 — 예비
    case linen = "bg_archive_linen"

    var imageName: String { rawValue }
}

// MARK: - 그리기

/// 픽셀 그림을 또렷하게(보간 없이) 키워 그려요.
/// `PixelArt("cover_forest")` → 원래 비율 그대로 주어진 틀에 맞춤
struct PixelArt: View {
    let name: String
    var contentMode: ContentMode = .fit

    init(_ name: String, contentMode: ContentMode = .fit) {
        self.name = name
        self.contentMode = contentMode
    }

    var body: some View {
        Image(name)
            .resizable()
            .interpolation(.none)
            .aspectRatio(contentMode: contentMode)
            .accessibilityHidden(true)
    }
}

extension View {
    /// 픽셀 무늬를 반복해서 깔아요 (앨범 속지, 테마 배경)
    func archiveTiled(_ imageName: String) -> some View {
        background(
            Image(imageName)
                .resizable(resizingMode: .tile)
                .interpolation(.none)
                .accessibilityHidden(true)
        )
    }
}

#Preview("아카이브 픽셀 그림") {
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            ScrollView(.horizontal) {
                HStack(alignment: .bottom, spacing: 12) {
                    ForEach(ArchiveCover.allCases) { cover in
                        VStack(spacing: 6) {
                            PixelArt(cover.imageName).frame(height: 104)
                            PixelArt(cover.spineImageName).frame(height: 92)
                            Color.clear.frame(width: 64, height: 32).archiveTiled(cover.paperImageName)
                            Text(cover.name)
                                .font(.egBody(12, .bold))
                                .foregroundStyle(cover.textColor)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(cover.color))
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            HStack(spacing: 12) {
                ForEach(PolaroidFrame.allCases) { PixelArt($0.imageName).frame(height: 80) }
                ForEach(ScrapTape.allCases) { PixelArt($0.imageName).frame(width: 40) }
            }
            .padding(.horizontal, 16)
            HStack(spacing: 14) {
                ForEach(ArchiveSticker.allCases) { sticker in
                    PixelArt(sticker.imageName).frame(width: sticker.naturalSize.width, height: sticker.naturalSize.height)
                }
                PixelArt(ArchiveProp.clip.imageName).frame(height: 24)
                PixelArt(ArchiveProp.pin.imageName).frame(height: 21)
                PixelArt(ArchiveProp.corner.imageName).frame(height: 18)
            }
            .padding(.horizontal, 16)
            HStack(spacing: 8) {
                ForEach([ArchiveBackdrop.shelf, .wall, .cork, .linen], id: \.self) { backdrop in
                    Color.clear.frame(height: 80).archiveTiled(backdrop.imageName)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 20)
    }
    .background(Color.EG.background)
}

// MARK: - 테마별 디자인 고르기 (만들기 · 설정)

/// 테마에서 고를 수 있는 디자인 한 개
struct ArchiveDesignOption: Identifiable, Hashable {
    let key: String
    let name: String
    let imageName: String
    /// 고르기 칸에서 그림 높이(pt)
    let previewHeight: CGFloat

    var id: String { key }
}

extension ArchiveTheme {
    /// 고르기 칸 제목 — "표지 · 앨범과 공통"
    var designTitle: String {
        switch self {
        case .book: "표지 · 앨범과 공통"
        case .album: "표지 · 책과 공통"
        case .polaroid: "폴라로이드 틀"
        case .scrapbook: "테이프"
        }
    }

    var designOptions: [ArchiveDesignOption] {
        switch self {
        case .book, .album:
            ArchiveCover.allCases.map { ArchiveDesignOption(key: $0.designKey, name: $0.name, imageName: $0.imageName, previewHeight: 78) }
        case .polaroid:
            PolaroidFrame.allCases.map { ArchiveDesignOption(key: $0.designKey, name: $0.name, imageName: $0.imageName, previewHeight: 72) }
        case .scrapbook:
            ScrapTape.allCases.map { ArchiveDesignOption(key: $0.designKey, name: "\($0.name) 테이프", imageName: $0.imageName, previewHeight: 15) }
        }
    }

    /// 테마 고르기 카드 아래 설명
    var summary: String {
        switch self {
        case .book: "책장에 꽂히는 앨범. 쪽을 넘겨 봐요"
        case .polaroid: "사진마다 캡션을 다는 즉석 사진"
        case .album: "칸이 나뉜 깔끔한 사진첩"
        case .scrapbook: "크라프트지에 테이프로 붙인 느낌"
        }
    }
}

// MARK: - 상세 화면 색 (ArchiveDetail · ArchiveAlbum · ArchivePolaroid · ArchiveScrapbook 디자인)

nonisolated extension ArchiveCover {
    /// 상세 머리띠 색 — 디자인의 표지 base 색 (그림에서 뽑은 color보다 한 톤 진해요)
    var headerColor: Color {
        switch self {
        case .forest: Color(hex: "#4E7A45")
        case .sea: Color(hex: "#2F5B8A")
        case .sunset: Color(hex: "#D8744E")
        case .blossom: Color(hex: "#E59AA6")
        case .night: Color(hex: "#2C2F57")
        case .tangerine: Color(hex: "#E9A93F")
        case .maple: Color(hex: "#9C3B2E")
        case .snow: Color(hex: "#9FB7C9")
        }
    }

    /// 앨범 속지 바탕색 (그 위에 paper_* 무늬를 깔아요)
    var pageColor: Color {
        switch self {
        case .forest: Color(hex: "#F3EEDC")
        case .sea: Color(hex: "#EEF3F3")
        case .sunset: Color(hex: "#FBEFE2")
        case .blossom: Color(hex: "#FBF1F0")
        case .night: Color(hex: "#33302B")
        case .tangerine: Color(hex: "#FBF3E2")
        case .maple: Color(hex: "#F5ECE0")
        case .snow: Color(hex: "#F2F5F7")
        }
    }

    /// 속지가 어두운지 (밤하늘) — 글자를 밝게
    var hasDarkPage: Bool { self == .night }
}

/// 테마별 상세 화면 바탕 · 머리띠
nonisolated struct ArchiveDetailStyle {
    let headerColor: Color
    /// 머리띠에 빗금 무늬 (책)
    let headerStripes: Bool
    let background: Color
    let backdrop: ArchiveBackdrop?
    /// "BOOK · 책"
    let badge: String

    init(theme: ArchiveTheme, designKey: String) {
        let cover = ArchiveCover(designKey: designKey)
        switch theme {
        case .book:
            self.init(cover.headerColor, stripes: true, Color(hex: "#B98456"), .shelf, "BOOK · 책")
        case .album:
            self.init(cover.headerColor, stripes: false, Color(hex: "#B98456"), .shelf, "ALBUM · 앨범")
        case .polaroid:
            self.init(Color(hex: "#4F8A8B"), stripes: false, Color(hex: "#EDE6DA"), nil, "POLAROID · 폴라로이드")
        case .scrapbook:
            self.init(Color(hex: "#7A5C3E"), stripes: false, Color(hex: "#8A5A36"), .shelf, "SCRAPBOOK · 스크랩북")
        }
    }

    private init(_ header: Color, stripes: Bool, _ background: Color, _ backdrop: ArchiveBackdrop?, _ badge: String) {
        headerColor = header
        headerStripes = stripes
        self.background = background
        self.backdrop = backdrop
        self.badge = badge
    }
}
