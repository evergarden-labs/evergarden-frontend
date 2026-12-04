//
//  NotificationAPI.swift
//  evergarden
//
//  알림 요청 정의 (evergardenapi.yaml 알림 태그 · NOTI-01 ~ NOTI-06)
//
//  사용 예:
//    let page = try await APIClient.shared.page(.notifications(page: 1))
//    let count = try await APIClient.shared.data(.unreadNotificationCount())
//
import Foundation

nonisolated extension APIRequest where Payload == [AppNotification], Meta == PageMeta {
    /// 알림 목록 (NOTI-01). 최근 순
    static func notifications(page: Int, size: Int = PageSize.default) -> Self {
        .get("/notifications", query: .page(page, size: size))
    }
}

nonisolated extension APIRequest where Payload == AppNotification, Meta == EmptyMeta {
    /// 하나 읽음 (NOTI-04). 내 알림이 아니면 404
    static func markNotificationRead(id: Int64) -> Self {
        .patch("/notifications/\(id)/read")
    }
}

nonisolated extension APIRequest where Payload == UnreadCount, Meta == EmptyMeta {
    /// 안 읽은 알림 개수 (NOTI-06)
    static func unreadNotificationCount() -> Self {
        .get("/notifications/unread-count")
    }

    /// 모두 읽음 (NOTI-04). 늘 0이 돌아와요
    static func markAllNotificationsRead() -> Self {
        .post("/notifications/read-all")
    }
}

nonisolated extension APIRequest where Payload == [NotificationSetting], Meta == EmptyMeta {
    /// 알림 설정 (NOTI-03)
    static func notificationSettings() -> Self {
        .get("/notifications/settings")
    }

    /// 알림 설정 바꾸기 (NOTI-03). 경고(WARNING)는 끌 수 없어요
    static func updateNotificationSettings(_ body: NotificationSettingsBody) -> Self {
        .patch("/notifications/settings", body: body)
    }
}
