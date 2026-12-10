//
//  CustomBottombar.swift
//  evergarden
//
//  Created by 유승진 on 6/16/26.
//
//  공통 하단 탭 — 화면 위에 떠 있는 '게임 메뉴 창'
//  - 크림 바탕 + 두꺼운 진갈색 픽셀 테두리 + 안쪽 베이지 띠, 모서리는 계단처럼 깎아요
//  - 6칸 균등 배치, 16×16 픽셀 아이콘 32 + 영문 라벨
//  - 고른 탭: 연두 칸 + 초록 테두리 + 라벨 앞 ▶ 커서
//
import SwiftUI

struct CustomBottomBar: View {
    @Binding var selectedTab: GardenTab
    /// 탭 아이콘 오른쪽 위 빨간 숫자 (MY MENU ← 안 읽은 알림)
    var badges: [GardenTab: String] = [:]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(GardenTab.allCases, id: \.self) { tab in
                BottomBarItem(tab: tab, isSelected: selectedTab == tab, badge: badges[tab]) {
                    selectedTab = tab
                }
            }
        }
        .padding(12) // 테두리 4 + 베이지 띠 4 + 여백 4
        .background(PixelWindowBackground())
        .padding(.horizontal, 10)
        .padding(.bottom, 20) // 홈 인디케이터 위로 띄워요
        // 글자를 크게 하는 설정에서도 6칸이 깨지지 않도록 상한
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// 진갈색 테두리 → 베이지 띠 → 크림 바탕, 모두 계단 모서리
private struct PixelWindowBackground: View {
    var body: some View {
        ZStack {
            PixelCornerShape(step: 4).fill(Color.EG.navBorder)
            PixelCornerShape(step: 4).fill(Color.EG.navInnerBorder).padding(4)
            PixelCornerShape(step: 3).fill(Color.EG.navBackground).padding(8)
        }
    }
}

/// 네 모서리를 두 칸 계단으로 깎은 네모 (픽셀 창 모양)
struct PixelCornerShape: Shape {
    var step: CGFloat = 4

    func path(in rect: CGRect) -> Path {
        let s = step, minX = rect.minX, minY = rect.minY, maxX = rect.maxX, maxY = rect.maxY
        var p = Path()
        p.move(to: CGPoint(x: minX + 2 * s, y: minY))
        p.addLine(to: CGPoint(x: maxX - 2 * s, y: minY))
        p.addLine(to: CGPoint(x: maxX - 2 * s, y: minY + s))
        p.addLine(to: CGPoint(x: maxX - s, y: minY + s))
        p.addLine(to: CGPoint(x: maxX - s, y: minY + 2 * s))
        p.addLine(to: CGPoint(x: maxX, y: minY + 2 * s))
        p.addLine(to: CGPoint(x: maxX, y: maxY - 2 * s))
        p.addLine(to: CGPoint(x: maxX - s, y: maxY - 2 * s))
        p.addLine(to: CGPoint(x: maxX - s, y: maxY - s))
        p.addLine(to: CGPoint(x: maxX - 2 * s, y: maxY - s))
        p.addLine(to: CGPoint(x: maxX - 2 * s, y: maxY))
        p.addLine(to: CGPoint(x: minX + 2 * s, y: maxY))
        p.addLine(to: CGPoint(x: minX + 2 * s, y: maxY - s))
        p.addLine(to: CGPoint(x: minX + s, y: maxY - s))
        p.addLine(to: CGPoint(x: minX + s, y: maxY - 2 * s))
        p.addLine(to: CGPoint(x: minX, y: maxY - 2 * s))
        p.addLine(to: CGPoint(x: minX, y: minY + 2 * s))
        p.addLine(to: CGPoint(x: minX + s, y: minY + 2 * s))
        p.addLine(to: CGPoint(x: minX + s, y: minY + s))
        p.addLine(to: CGPoint(x: minX + 2 * s, y: minY + s))
        p.closeSubpath()
        return p
    }
}

private struct BottomBarItem: View {
    let tab: GardenTab
    let isSelected: Bool
    let badge: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(tab.imageName)
                    .resizable()
                    .interpolation(.none) // 픽셀 그림이 뭉개지지 않게
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .overlay(alignment: .topTrailing) {
                        if let badge {
                            EGCountBadge(text: badge)
                                .offset(x: 10, y: -6)
                        }
                    }

                // 좁은 폰 · 큰 글씨에서 'COMMUNITY'가 옆 칸을 침범하지 않게, 칸에 안 들어가면 글자를 조금씩 줄여요
                HStack(spacing: 1) {
                    if isSelected {
                        // 게임 메뉴의 선택 커서
                        Text("▶")
                            .font(.system(size: 6, weight: .black))
                    }
                    Text(tab.label)
                        .font(.egBody(9.5, .bold, relativeTo: .caption2))
                        .kerning(0.2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(isSelected ? Color.EG.navActive : Color.EG.navInactive)
                .padding(.horizontal, 3)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 7)
            .padding(.bottom, 5)
            .background {
                if isSelected {
                    ZStack {
                        PixelCornerShape(step: 3).fill(Color.EG.navActiveBorder)
                        PixelCornerShape(step: 2).fill(Color.EG.navActiveHighlight).padding(3)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.accessibilityName)
        .accessibilityValue(badge.map { "안 읽은 알림 \($0)개" } ?? "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview("하단 탭") {
    @Previewable @State var tab: GardenTab = .planner
    let _ = EGFont.registerAll()
    VStack {
        Spacer()
        CustomBottomBar(selectedTab: $tab, badges: [.myMenu: "3"])
    }
    .background(Color.EG.background)
}
