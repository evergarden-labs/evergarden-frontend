import SwiftUI

struct ContentView: View {
    @State private var selectedTab: GardenTab = .garden
    /// 상세 화면 등에서 `.egHidesTabBar()`로 하단 탭 바를 숨김
    @State private var tabBar = EGTabBarVisibility()
    /// 안 읽은 알림 개수 — 종 버튼 · MY MENU 탭 배지 (NOTI-06)
    @State private var unreadNotifications = UnreadNotifications()
    /// 위치 캡슐 확인 · 알림에서 캡슐 상세로 (TC-04)
    @State private var capsuleWatcher = CapsuleUnlockWatcher()
    /// 위치 캡슐이 열렸다고 알려 주는 토스트
    @State private var toast: EGToast?
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some View {
        ZStack {
            // 1. 하단 바 탭 선택에 따라 메인 알맹이 화면 갈아끼우기
            Group {
                switch selectedTab {
                case .garden:
                    GardenView()
                    
                case .archive:
                    ArchiveListView()
                    
                case .planner:
                    PlannerListView()
                        
                case .timeCapsule:
                    TimeCapsuleListView()
                    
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
        .environment(capsuleWatcher)
        // 알림에서 다른 탭으로 보낼 때 (타임캡슐 알림 → CAPSULE 탭, 열 캡슐은 capsuleWatcher에)
        .environment(\.selectTab, { tab in selectedTab = tab })
        // 앱이 켜질 때 · 다시 앞으로 올 때 안 읽은 개수를 새로 받아요 (푸시가 없어서)
        .task {
            await unreadNotifications.refresh()
            await checkNearbyCapsules()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await unreadNotifications.refresh()
                await checkNearbyCapsules()
            }
        }
        .egToast($toast)
        // 화면 전환 시 뜨는 빈 여백을 기본 바닐라 크림 색상으로 지정
        .background(Color.egBase.ignoresSafeArea())
    }

    private func openCapsule(_ id: Int64) {
        capsuleWatcher.pendingCapsuleId = id
        selectedTab = .timeCapsule
    }

    /// 지금 자리에서 열린 위치 캡슐이 있으면 알려 줘요 (서버가 알림도 만들어요)
    private func checkNearbyCapsules() async {
        let unlocked = await capsuleWatcher.checkNearby()
        guard let first = unlocked.first else { return }
        await unreadNotifications.refresh()
        let message = unlocked.count == 1
            ? "'\(first.title)' 캡슐을 열 수 있어요"
            : "캡슐 \(unlocked.count)개를 열 수 있어요"
        toast = EGToast(message, actionTitle: "보러 가기", duration: 5) {
            if unlocked.count == 1 { openCapsule(first.capsuleId) } else { selectedTab = .timeCapsule }
        }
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
