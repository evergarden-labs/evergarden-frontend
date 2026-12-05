//
//  NotificationSettingsModel.swift
//  evergarden
//
//  알림 설정 화면의 상태 (NOTI-03)
//  - 종류별 켜기 · 끄기만 있어요. 경고(WARNING)는 서버가 editable=false로 주고 끌 수 없어요
//  - 누르면 먼저 화면에서 바꾸고 서버에 보내요. 실패하면 되돌리고 토스트
//  - 꺼 둔 동안 생긴 알림은 서버에 저장되지 않아요
//
import Observation
import SwiftUI

@Observable
final class NotificationSettingsModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var settings: [NotificationSetting] = []
    private(set) var error: APIError?
    /// 서버에 보내는 중인 종류 (연달아 누르지 않게)
    private(set) var saving: Set<NotificationKind> = []
    var transientMessage: String?

    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func load() async {
        if settings.isEmpty { phase = .loading }
        do {
            settings = visible(try await client.data(.notificationSettings()))
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if settings.isEmpty {
                error = apiError
                phase = .failed
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    func set(_ kind: NotificationKind, enabled: Bool) async {
        guard let index = settings.firstIndex(where: { $0.type == kind }),
              settings[index].editable, settings[index].enabled != enabled, !saving.contains(kind) else { return }
        settings[index].enabled = enabled
        saving.insert(kind)
        defer { saving.remove(kind) }
        do {
            settings = visible(try await client.data(.updateNotificationSettings(NotificationSettingsBody([(kind, enabled)]))))
        } catch let apiError as APIError {
            if let i = settings.firstIndex(where: { $0.type == kind }) { settings[i].enabled = !enabled }
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }

    /// 앱이 모르는 종류는 설명을 붙일 수 없어서 빼요
    private func visible(_ list: [NotificationSetting]) -> [NotificationSetting] {
        list.filter { if case .unknown = $0.type { return false } else { return true } }
    }
}

extension NotificationKind {
    /// 디자인 '알림 설정'의 이름
    var settingTitle: String {
        switch self {
        case .collabInvite: "공동 편집 초대"
        case .capsuleUnlock: "타임캡슐 열림"
        case .capsuleReceived: "타임캡슐 도착"
        case .capsuleOpened: "보낸 타임캡슐 열림"
        case .warning: "이용 제재 안내"
        case .unknown(let raw): raw
        }
    }

    var settingDescription: String {
        switch self {
        case .collabInvite: "다른 사람이 아카이브를 함께 꾸미자고 초대하면 알려드려요."
        case .capsuleUnlock: "정해둔 날짜가 되거나 지정한 장소 근처에 가면 알려드려요."
        case .capsuleReceived: "다른 사람이 나에게 타임캡슐을 보내면 알려드려요."
        case .capsuleOpened: "내가 보낸 타임캡슐을 받은 사람이 열면 알려드려요."
        case .warning: "경고·차단 같은 계정 관련 안내예요."
        case .unknown: ""
        }
    }
}
