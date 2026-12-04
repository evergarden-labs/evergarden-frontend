//
//  UnreadNotifications.swift
//  evergarden
//
//  안 읽은 알림 개수 (NOTI-06). 마이페이지 종 버튼 · MY MENU 탭 배지가 같이 봐요.
//  - 앱이 켜질 때 · 다시 앞으로 올 때 서버에서 새로 받아요
//  - 알림 화면에서 읽으면 바로 줄여서, 서버를 다시 부르지 않아도 배지가 맞아요
//
import Observation
import SwiftUI

@Observable
final class UnreadNotifications {
    private(set) var count = 0

    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// 서버에서 다시 받기. 실패하면 이전 숫자를 그대로 둬요 (배지 하나 때문에 오류를 띄우지 않아요)
    func refresh() async {
        guard let fresh = try? await client.data(.unreadNotificationCount()) else { return }
        count = max(0, fresh.unreadCount)
    }

    /// 서버가 알려 준 숫자로 맞추기 (모두 읽음 뒤 등)
    func set(_ value: Int) {
        count = max(0, value)
    }

    /// 하나 읽음
    func decrement() {
        count = max(0, count - 1)
    }

    /// 배지 글자. 100개부터는 "99+"
    var badgeText: String? { Self.badgeText(count) }

    /// 0이면 nil, 100개부터는 "99+" — 알림 화면 머리의 숫자도 같은 규칙
    static func badgeText(_ count: Int) -> String? {
        count > 0 ? (count > 99 ? "99+" : "\(count)") : nil
    }
}

// MARK: - 빨간 숫자 배지 (디자인 '마이페이지' 종 버튼)

/// 빨간 바탕 · 흰 숫자 · 크림색 테두리. 최소 20
struct EGCountBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.egBody(11, .bold))
            .foregroundStyle(.white)
            .monospacedDigit()
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 20)
            .background(Capsule().fill(Color.EG.badge))
            .overlay(Capsule().strokeBorder(Color.EG.surface, lineWidth: 2))
            .fixedSize()
            .accessibilityHidden(true)
    }
}
