//
//  EGBackground.swift
//  evergarden
//
//  메뉴별 픽셀 배경 (디자인 캔버스 '배경 규칙 (픽셀)' 노트)
//  - 화면 바탕에 은은한 픽셀 무늬를 144pt 단위로 반복합니다 (지도만 192×144).
//    아카이브: 꽃잎 · 플래너: 지도 모눈과 점선 길 · 타임캡슐: 반짝이 별
//    커뮤니티: 하트·말풍선 · 마이·알림: 새싹 · 정원·인증: 풀포기 · 지도: 구름 낀 하늘
//  - 무늬는 바탕에만. 버튼·카드·시트·입력칸·사진 위에는 깔지 않습니다.
//    (카드 등은 자기 바탕색이 있으므로 이 배경 위에 그냥 올리면 됩니다)
//  - 이미 장면이 있는 화면(정원 일러스트, 아카이브 테마 상세, 타임캡슐 밤하늘)은 쓰지 않습니다.
//
//  사용 예:
//    ScrollView { ... }
//        .egPixelBackground(.planner)
//
import SwiftUI

enum EGPattern {
    case archive, planner, capsule, community, my, garden, map

    var tileImageName: String {
        switch self {
        case .archive: return "bg_tile_archive"
        case .planner: return "bg_tile_planner"
        case .capsule: return "bg_tile_capsule"
        case .community: return "bg_tile_community"
        case .my: return "bg_tile_my"
        case .garden: return "bg_tile_garden"
        case .map: return "bg_tile_map"
        }
    }

    /// 타일이 다 그려지기 전이나 타일 바깥에 보이는 바탕색
    var baseColor: Color {
        self == .map ? .EG.mapSky : .EG.background
    }
}

struct EGPixelBackground: View {
    let pattern: EGPattern

    var body: some View {
        Image(pattern.tileImageName)
            .resizable(resizingMode: .tile)
            .interpolation(.none)
            .background(pattern.baseColor)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

extension View {
    /// 화면 전체 바탕에 메뉴별 픽셀 무늬를 깝니다. 안전 영역 바깥까지 채웁니다.
    func egPixelBackground(_ pattern: EGPattern) -> some View {
        background(EGPixelBackground(pattern: pattern))
    }
}

#Preview("픽셀 배경") {
    @Previewable @State var pattern: EGPattern = .planner
    let _ = EGFont.registerAll()
    let all: [(EGPattern, String)] = [(.archive, "아카이브"), (.planner, "플래너"), (.capsule, "타임캡슐"),
                                      (.community, "커뮤니티"), (.my, "마이"), (.garden, "정원"), (.map, "지도")]
    VStack(alignment: .leading, spacing: 12) {
        Text("여행 플래너").font(.egScreenTitle).foregroundStyle(Color.EG.textTitle)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(all, id: \.1) { item in
                    EGChip(item.1, style: pattern == item.0 ? .filterOn : .filterOff) { pattern = item.0 }
                }
            }
        }
        Text("카드는 무늬 위에 자기 바탕색으로 올라갑니다.")
            .font(.egCaption)
            .foregroundStyle(Color.EG.textBody)
            .frame(maxWidth: .infinity, alignment: .leading)
            .egCard()
        Spacer()
    }
    .padding(20)
    .egPixelBackground(pattern)
}
