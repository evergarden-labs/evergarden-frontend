//
//  ArchiveMembersModel.swift
//  evergarden
//
//  함께 꾸미는 사람 (ARCH-10 초대 · ARCH-13 나가기 · ARCH-14 공동 편집 종료)
//  - 초대는 만든 사람만. 닉네임이 **정확히 같은** 사용자를 찾아요 (GET /users/search)
//  - 이미 참여 중 · 답을 기다리는 사람은 초대 버튼을 미리 막아요 (409 ALREADY_COLLABORATOR · ALREADY_INVITED)
//  - 초대를 받은 쪽의 수락 · 거절은 알림에서 해요 (알림 단계)
//  - 나가기는 함께 편집하는 사람만, 종료는 만든 사람만
//
import Observation
import SwiftUI

@Observable
final class ArchiveMembersModel {
    let archive: ArchiveDetailModel

    /// 검색창 글자
    var query = ""
    private(set) var results: [PublicProfile] = []
    /// 마지막으로 찾은 닉네임 (결과 없음 안내용). nil이면 아직 안 찾음
    private(set) var searchedNickname: String?
    private(set) var isSearching = false
    private(set) var invitingId: Int64?
    private(set) var isWorking = false
    var problem: (title: String, message: String)?

    @ObservationIgnored private let client: APIClient

    init(archive: ArchiveDetailModel, client: APIClient = .shared) {
        self.archive = archive
        self.client = client
    }

    // MARK: - 화면에 쓰는 값

    var isOwner: Bool { archive.detail?.myRole == .owner }
    var isClosed: Bool { archive.isReadOnly }
    var canInvite: Bool { isOwner && !isClosed }

    private var collaborators: [Collaborator] { archive.detail?.collaborators ?? [] }

    /// 참여 중 — 만든 사람 먼저, 그다음 들어온 순서
    var joined: [Collaborator] {
        collaborators.filter { $0.status == .joined }.sorted { lhs, rhs in
            if lhs.role != rhs.role { return lhs.role == .owner }
            return (lhs.joinedAt ?? .distantPast) < (rhs.joinedAt ?? .distantPast)
        }
    }

    /// 답을 기다리는 중 — 최근 초대 먼저
    var pending: [Collaborator] {
        collaborators.filter { $0.status == .invited }
            .sorted { ($0.invitedAt ?? .distantPast) > ($1.invitedAt ?? .distantPast) }
    }

    func isMe(_ userId: Int64) -> Bool { userId == archive.myUserId }

    /// 지금 이 아카이브에 접속해 있는지 (실시간 연결이 있을 때만 알 수 있어요)
    func isOnline(_ userId: Int64) -> Bool {
        archive.realtime.activeEditors.contains { $0.userId == userId }
    }

    var hasPresence: Bool { archive.realtime.state == .live }

    enum InviteState { case none, joined, invited }

    func inviteState(of userId: Int64) -> InviteState {
        switch collaborators.first(where: { $0.userId == userId })?.status {
        case .joined: .joined
        case .invited: .invited
        default: .none
        }
    }

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: - 찾기 · 초대

    func search() async {
        let nickname = trimmedQuery
        guard !nickname.isEmpty else {
            results = []
            searchedNickname = nil
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await client.data(.searchUsers(nickname: nickname))
            guard nickname == trimmedQuery else { return }
            results = found
            searchedNickname = nickname
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            problem = ("찾지 못했어요.", error.userMessage)
        } catch {}
    }

    func invite(_ profile: PublicProfile) async {
        invitingId = profile.userId
        defer { invitingId = nil }
        problem = nil
        do {
            _ = try await client.data(.inviteCollaborator(archiveId: archive.archiveId, userId: profile.userId))
        } catch let error as APIError {
            switch error.code {
            case .alreadyInvited, .alreadyCollaborator:
                break // 목록만 다시 받으면 버튼이 맞게 바뀌어요
            case .userNotFound:
                problem = ("이 사용자를 찾을 수 없어요.", "탈퇴했거나 닉네임이 바뀌었을 수 있어요.")
            case .collaborationClosed:
                problem = ("공동 편집이 끝난 아카이브예요.", "더 초대할 수 없어요.")
            default:
                if error.kind != .cancelled { problem = ("초대하지 못했어요.", error.userMessage) }
            }
        } catch {}
        // 처음 초대하면 공동 편집이 열려요(OPEN) — 상세를 다시 받아 참여자 · 상태를 맞춰요
        await archive.load()
    }

    // MARK: - 종료 · 나가기

    /// 공동 편집 끝내기 (만든 사람). 끝나면 모두 보기만 해요
    func closeCollaboration() async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            archive.apply(try await client.data(.closeCollaboration(archiveId: archive.archiveId)))
            archive.realtime.stop()
            return true
        } catch let error as APIError {
            if error.kind != .cancelled { problem = ("공동 편집을 끝내지 못했어요.", error.userMessage) }
            await archive.load()
            return false
        } catch {
            return false
        }
    }

    /// 이 아카이브에서 나가기 (함께 편집하는 사람). 내 목록에서 빠져요
    func leave() async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            _ = try await client.data(.leaveCollaboration(archiveId: archive.archiveId))
            archive.realtime.stop()
            return true
        } catch let error as APIError {
            if error.kind != .cancelled { problem = ("나가지 못했어요.", error.userMessage) }
            return false
        } catch {
            return false
        }
    }
}
