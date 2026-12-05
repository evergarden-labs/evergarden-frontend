//
//  NotificationModels.swift
//  evergarden
//
//  알림 (evergardenapi.yaml /notifications · NOTI-01 ~ NOTI-06)
//  - 지금은 앱 안 알림만 있어요. 푸시는 없어요 (ADR-047)
//  - 종류: 공동 편집 초대 · 타임캡슐 열림 · 경고. 경고는 끌 수 없어요
//
import Foundation

/// 알림 종류. 앱이 모르는 새 종류가 와도 목록이 깨지지 않게 `unknown`으로 받아요
nonisolated enum NotificationKind: Hashable, Sendable, Decodable {
    /// 공동 편집 초대 (NOTI-02)
    case collabInvite
    /// 타임캡슐 해제 (TC-04)
    case capsuleUnlock
    /// 다른 사람이 보낸 타임캡슐이 도착 (받는 사람에게)
    case capsuleReceived
    /// 내가 보낸 타임캡슐을 받는 사람이 엶 (보낸 사람에게)
    case capsuleOpened
    /// 경고 (NOTI-05). 끌 수 없어요
    case warning
    case unknown(String)

    init(rawValue: String) {
        switch rawValue {
        case "COLLAB_INVITE": self = .collabInvite
        case "CAPSULE_UNLOCK": self = .capsuleUnlock
        case "CAPSULE_RECEIVED": self = .capsuleReceived
        case "CAPSULE_OPENED": self = .capsuleOpened
        case "WARNING": self = .warning
        default: self = .unknown(rawValue)
        }
    }

    var rawValue: String {
        switch self {
        case .collabInvite: "COLLAB_INVITE"
        case .capsuleUnlock: "CAPSULE_UNLOCK"
        case .capsuleReceived: "CAPSULE_RECEIVED"
        case .capsuleOpened: "CAPSULE_OPENED"
        case .warning: "WARNING"
        case .unknown(let raw): raw
        }
    }

    init(from decoder: Decoder) throws {
        self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
    }
}

/// 알림을 눌렀을 때 갈 곳
nonisolated enum NotificationTarget: Hashable, Sendable, Decodable {
    case archive
    case timeCapsule
    /// 제재 안내 (경고)
    case sanction
    case unknown(String)

    init(from decoder: Decoder) throws {
        switch try decoder.singleValueContainer().decode(String.self) {
        case "ARCHIVE": self = .archive
        case "TIME_CAPSULE": self = .timeCapsule
        case "SANCTION": self = .sanction
        case let other: self = .unknown(other)
        }
    }
}

/// 알림 한 건 (명세 `Notification`)
nonisolated struct AppNotification: Decodable, Hashable, Sendable, Identifiable {
    let notificationId: Int64
    let type: NotificationKind
    let title: String
    let body: String
    let targetType: NotificationTarget?
    let targetId: Int64?
    var isRead: Bool
    let createdAt: Date

    var id: Int64 { notificationId }
}

/// 안 읽은 알림 개수 (NOTI-06). 모두 읽음(NOTI-04) 뒤에는 늘 0
nonisolated struct UnreadCount: Decodable, Equatable, Sendable {
    let unreadCount: Int
}

/// 종류별 받기 설정 (NOTI-03). `editable`이 false면 끌 수 없어요 (경고)
nonisolated struct NotificationSetting: Decodable, Hashable, Sendable {
    let type: NotificationKind
    var enabled: Bool
    let editable: Bool
}

/// PATCH /notifications/settings. 보낸 종류만 바뀌어요
nonisolated struct NotificationSettingsBody: Encodable, Sendable {
    struct Item: Encodable, Sendable {
        let type: String
        let enabled: Bool
    }

    let settings: [Item]

    init(_ changes: [(NotificationKind, Bool)]) {
        settings = changes.map { Item(type: $0.0.rawValue, enabled: $0.1) }
    }
}
