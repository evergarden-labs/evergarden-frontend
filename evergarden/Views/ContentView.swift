import SwiftUI

struct ContentView: View {
    @State private var selectedTab: GardenTab = .garden
    @State private var currentArchiveCount = 0 // 앱의 핵심 데이터를 상위에서 통제
    /// 상세 화면 등에서 `.egHidesTabBar()`로 하단 탭 바를 숨김
    @State private var tabBar = EGTabBarVisibility()
    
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
                    CustomBottomBar(selectedTab: $selectedTab)
                }
                .ignoresSafeArea(edges: .bottom)
                .transition(.move(edge: .bottom))
            }
        }
        .environment(tabBar)
        // 화면 전환 시 뜨는 빈 여백을 기본 바닐라 크림 색상으로 지정
        .background(Color.egBase.ignoresSafeArea())
    }
}

#Preview {
    ContentView()
        .environment(AppSession())
}
