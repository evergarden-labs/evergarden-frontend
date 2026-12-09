//
//  CustomBottombar.swift
//  evergarden
//
//  Created by 유승진 on 6/16/26.
//
//  공통 하단 탭 (디자인 캔버스 '8 공통 컴포넌트 › 하단 탭')
//  - 짙은 갈색 바탕, 위쪽 모서리만 26 둥글게
//  - 6칸 균등 배치, 픽셀 아이콘 32 + 영문 라벨
//  - 선택된 탭: 은은한 밝은 바탕 + 노란 글자, 나머지는 살짝 흐리게
//
import SwiftUI

struct CustomBottomBar: View {
    @Binding var selectedTab: GardenTab
    /// 탭 아이콘 오른쪽 위 빨간 숫자 (MY MENU ← 안 읽은 알림)
    var badges: [GardenTab: String] = [:]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(GardenTab.allCases, id: \.self) { tab in
                BottomBarItem(tab: tab, isSelected: selectedTab == tab, badge: badges[tab]) {
                    selectedTab = tab
                }
            }
        }
        .padding(.top, 10)
        .padding(.horizontal, 6)
        .padding(.bottom, 22) // 홈 인디케이터 영역
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
                .fill(Color.EG.navBackground)
                .ignoresSafeArea(edges: .bottom)
        )
        // 글자를 크게 하는 설정에서도 6칸이 깨지지 않도록 상한
        .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

private struct BottomBarItem: View {
    let tab: GardenTab
    let isSelected: Bool
    let badge: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(tab.imageName)
                    .resizable()
                    .interpolation(.none) // 픽셀 그림이 뭉개지지 않게
                    .scaledToFit()
                    .frame(maxWidth: 44, maxHeight: 32)
                    .frame(height: 32)
                    .opacity(isSelected ? 1 : 0.8)
                    .overlay(alignment: .topTrailing) {
                        if let badge {
                            EGCountBadge(text: badge)
                                .offset(x: 10, y: -6)
                        }
                    }

                // 좁은 폰 · 큰 글씨에서 'COMMUNITY'가 옆 칸을 침범하지 않게, 칸에 안 들어가면 글자를 조금씩 줄여요
                Text(tab.label)
                    .font(.egBody(9.5, .bold, relativeTo: .caption2))
                    .kerning(0.2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(isSelected ? Color.EG.navActive : Color.EG.navInactive)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 14)
                    .fill(isSelected ? Color.EG.navActiveHighlight : .clear)
            )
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
        CustomBottomBar(selectedTab: $tab)
    }
    .background(Color.EG.background)
}
