import SwiftUI

struct ContentView: View {
    @State private var selectedTab: GardenTab = .garden
    @State private var currentArchiveCount = 0 // 앱의 핵심 데이터를 상위에서 통제
    /// 상세 화면 등에서 `.egHidesTabBar()`로 하단 탭 바를 숨김
    @State private var tabBar = EGTabBarVisibility()
    /// 안 읽은 알림 개수 — 종 버튼 · MY MENU 탭 배지 (NOTI-06)
    @State private var unreadNotifications = UnreadNotifications()
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some View {
        ZStack {
            // 1. 하단 바 탭 선택에 따라 메인 알맹이 화면 갈아끼우기
            Group {
                switch selectedTab {
                case .garden:
                    MainGardenView(currentArchiveCount: $currentArchiveCount)
                    
                case .archive:
                    ArchiveListView()
                    
                case .planner:
                    PlannerListView()
                        
                case .timeCapsule:
                    TimeCapsuleView()
                    
                case .community:
                    CommunityView()
                    
                case .myMenu:
                    // 🌟 마이페이지 화면 완벽 연결!
                    MyPageView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
            // 2. 커스텀 하단 바 (상세 화면에서는 숨김)
            if tabBar.isVisible {
                VStack {
                    Spacer()
                    CustomBottomBar(selectedTab: $selectedTab,
                                    badges: [.myMenu: unreadNotifications.badgeText].compactMapValues { $0 })
                }
                .ignoresSafeArea(edges: .bottom)
                .transition(.move(edge: .bottom))
            }
        }
        .environment(tabBar)
        .environment(unreadNotifications)
        // 알림에서 다른 탭으로 보낼 때 (타임캡슐 알림 → CAPSULE 탭)
        .environment(\.selectTab, { tab in selectedTab = tab })
        // 앱이 켜질 때 · 다시 앞으로 올 때 안 읽은 개수를 새로 받아요 (푸시가 없어서)
        .task { await unreadNotifications.refresh() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await unreadNotifications.refresh() }
        }
        // 화면 전환 시 뜨는 빈 여백을 기본 바닐라 크림 색상으로 지정
        .background(Color.egBase.ignoresSafeArea())
    }
}

extension EnvironmentValues {
    /// 하단 탭 바꾸기. 깊은 화면(알림 등)에서 다른 탭으로 보낼 때 써요
    @Entry var selectTab: (GardenTab) -> Void = { _ in }
}

#Preview {
    ContentView()
        .environment(AppSession())
}
