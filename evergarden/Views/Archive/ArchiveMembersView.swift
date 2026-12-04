//
//  ArchiveMembersView.swift
//  evergarden
//
//  함께 꾸미는 사람 — 디자인 캔버스 '4 아카이브 › ArchiveMembers'
//  초대하기(만든 사람) → 참여 중 → 답을 기다리는 중 → 규칙 안내 → 공동 편집 종료 / 나가기
//  - 디자인의 "3시간 전에 편집"은 서버가 주지 않아서, 접속 중이 아니면 들어온 날을 보여요
//
import SwiftUI

struct ArchiveMembersView: View {
    /// 나가기 · 종료 뒤 — 나가면 목록으로, 종료면 보기 화면으로
    var onLeft: () -> Void
    var onClosed: () -> Void

    @State private var model: ArchiveMembersModel
    @State private var confirm = false
    @State private var searchTask: Task<Void, Never>?
    @Environment(\.dismiss) private var dismiss

    init(archive: ArchiveDetailModel, onLeft: @escaping () -> Void, onClosed: @escaping () -> Void) {
        _model = State(initialValue: ArchiveMembersModel(archive: archive))
        self.onLeft = onLeft
        self.onClosed = onClosed
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if model.canInvite { inviteSection }
                    joinedSection
                    if !model.pending.isEmpty { pendingSection }
                    if let problem = model.problem {
                        EGBanner(.error, title: problem.title, problem.message)
                    }
                    Text(ruleText)
                        .font(.egBody(12))
                        .lineSpacing(3)
                        .foregroundStyle(Color.EG.textSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceSunken))
                    if let dangerLabel {
                        Button {
                            confirm = true
                        } label: {
                            if model.isWorking {
                                ProgressView().tint(Color(hex: "#B3261E"))
                            } else {
                                Text(dangerLabel).foregroundStyle(Color(hex: "#B3261E"))
                            }
                        }
                        .buttonStyle(.eg(.secondary, fullWidth: true))
                        .disabled(model.isWorking)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await model.archive.load() }
        }
        .egPixelBackground(.archive)
        // 수락 · 거절 · 나가기는 실시간으로 오지 않아요 — 열 때마다 참여자를 새로 받아요
        .task { await model.archive.load() }
        .egConfirm(isPresented: $confirm,
                   title: model.isOwner ? "공동 편집을 끝낼까요?" : "이 아카이브에서 나갈까요?",
                   message: model.isOwner ? "모두 보기만 할 수 있게 돼요. 참여자는 복제해서 자기 아카이브로 가져갈 수 있어요."
                                          : "내 아카이브 목록에서 빠지고 편집할 수 없어요.",
                   confirmTitle: model.isOwner ? "종료" : "나가기") {
            Task {
                if model.isOwner {
                    if await model.closeCollaboration() { onClosed() }
                } else {
                    if await model.leave() { onLeft() }
                }
            }
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")

            VStack(alignment: .leading, spacing: 0) {
                Text("함께 꾸미는 사람")
                    .font(.egDisplay(24))
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
                Text("\(model.archive.title) · \(model.archive.theme.name)")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 초대하기

    private var inviteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("초대하기")
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.EG.textSecondary)
                TextField("닉네임으로 찾기", text: $model.query)
                    .font(.egBody(15))
                    .foregroundStyle(Color.EG.textTitle)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { runSearch(now: true) }
                if model.isSearching { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Capsule().fill(Color.EG.surfaceInput))
            .overlay(Capsule().stroke(Color.EG.outline, lineWidth: 2))
            .onChange(of: model.query) { _, _ in runSearch(now: false) }

            Text("에버가든에 가입한 사람만 닉네임으로 찾을 수 있어요. 닉네임을 정확히 적어 주세요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)

            if !model.results.isEmpty {
                VStack(spacing: 6) {
                    ForEach(model.results) { profile in resultRow(profile) }
                }
            } else if let nickname = model.searchedNickname, nickname == model.trimmedQuery {
                Text("'\(nickname)' 닉네임을 찾지 못했어요.\n닉네임을 정확히 입력했는지 확인해 주세요.")
                    .font(.egBody(13))
                    .lineSpacing(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color.EG.textSecondary)
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surfaceSunken))
            }
        }
    }

    /// 글자를 멈추고 잠깐 뒤에 찾아요 (정확히 같은 닉네임만 나와서 글자마다 찾을 필요 없음)
    private func runSearch(now: Bool) {
        searchTask?.cancel()
        searchTask = Task {
            if !now { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled else { return }
            await model.search()
        }
    }

    private func resultRow(_ profile: PublicProfile) -> some View {
        let state = model.inviteState(of: profile.userId)
        let isMe = model.isMe(profile.userId)
        return HStack(spacing: 10) {
            avatar(profile.nickname, color: avatarColor(profile.userId), size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.nickname)
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.green)
                if let note = isMe ? "나예요" : note(for: state) {
                    Text(note).font(.egBody(12)).foregroundStyle(Color.EG.textPlaceholder)
                }
            }
            Spacer(minLength: 0)
            if state == .none && !isMe {
                Button {
                    Task { await model.invite(profile) }
                } label: {
                    if model.invitingId == profile.userId {
                        ProgressView().tint(Color.EG.textTitle)
                    } else {
                        Text("초대")
                    }
                }
                .buttonStyle(.eg(.primary, size: .small))
                .disabled(model.invitingId != nil)
            } else {
                Text(isMe || state == .joined ? "참여 중" : "초대함")
                    .font(.egDisplay(15))
                    .foregroundStyle(Color.EG.textPlaceholder)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Capsule().fill(Color.EG.surfaceSunken))
                    .overlay(Capsule().stroke(Color.EG.lineSoft, lineWidth: 2))
            }
        }
        .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 8))
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 2))
    }

    private func note(for state: ArchiveMembersModel.InviteState) -> String? {
        switch state {
        case .joined: "이미 함께 편집하고 있어요"
        case .invited: "답을 기다리는 중이에요"
        case .none: nil
        }
    }

    // MARK: - 참여 중 · 기다리는 중

    private var joinedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("참여 중", count: model.joined.count, color: Color.EG.green)
            VStack(spacing: 6) {
                ForEach(model.joined) { member in memberRow(member) }
            }
        }
    }

    private func memberRow(_ member: Collaborator) -> some View {
        let online = model.isOnline(member.userId)
        return HStack(spacing: 10) {
            avatar(member.nickname, color: avatarColor(member.userId), size: 40)
                .overlay(alignment: .bottomTrailing) {
                    if model.hasPresence {
                        Circle()
                            .fill(online ? Color(hex: "#3FA34D") : Color.EG.buttonDisabledLine)
                            .frame(width: 12, height: 12)
                            .overlay(Circle().stroke(Color.EG.surface, lineWidth: 2))
                            .offset(x: 3, y: 3)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(member.nickname)
                        .font(.egBody(15, .bold))
                        .foregroundStyle(Color.EG.textTitle)
                    if model.isMe(member.userId) {
                        Text("(나)").font(.egBody(11)).foregroundStyle(Color.EG.textSecondary)
                    }
                }
                Text(online ? "지금 편집 중" : joinedText(member))
                    .font(.egBody(12))
                    .foregroundStyle(online ? Color.EG.green : Color.EG.textPlaceholder)
            }
            Spacer(minLength: 0)
            Text(member.role == .owner ? "소유자" : "편집자")
                .font(.egBody(11, .bold))
                .foregroundStyle(Color.EG.textTitle)
                .padding(.horizontal, 9)
                .padding(.vertical, 2)
                .background(Capsule().fill(member.role == .owner ? Color(hex: "#F9D58C") : Color(hex: "#EFE6D8")))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private var pendingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("답을 기다리는 중", count: model.pending.count, color: Color(hex: "#A0521A"))
            VStack(spacing: 6) {
                ForEach(model.pending) { member in
                    HStack(spacing: 10) {
                        Text(String(member.nickname.prefix(1)))
                            .font(.egBody(14, .bold))
                            .foregroundStyle(Color.EG.textPlaceholder)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Color.EG.surfaceMuted))
                            .overlay(Circle().strokeBorder(Color.EG.lineDashed, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(member.nickname)
                                .font(.egBody(15, .bold))
                                .foregroundStyle(Color.EG.textSecondary)
                            Text("\(shortDate(member.invitedAt) ?? "최근")에 초대 · 수락하면 바로 함께 편집해요")
                                .font(.egBody(12))
                                .foregroundStyle(Color(hex: "#A0521A"))
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: "#FFFDF8")))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(Color.EG.lineMuted, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: - 안내 · 버튼

    private var ruleText: String {
        if model.isClosed {
            return "공동 편집이 끝난 아카이브예요. 모두 보기만 할 수 있고, 참여자는 자기 아카이브로 복제해 갈 수 있어요."
        }
        return model.isOwner
            ? "같은 사진을 동시에 고치면 나중에 저장한 쪽이 남아요. 공동 편집을 종료하면 모두 보기만 할 수 있고, 참여자는 자기 아카이브로 복제해 갈 수 있어요."
            : "나가면 이 아카이브가 내 목록에서 빠지고 더 이상 편집할 수 없어요. 다시 참여하려면 소유자가 다시 초대해야 해요."
    }

    /// 종료는 함께 편집 중일 때만, 나가기는 함께 편집하는 사람만
    private var dangerLabel: String? {
        guard let status = model.archive.detail?.collaborationStatus else { return nil }
        if model.isOwner { return status == .open ? "공동 편집 종료" : nil }
        return status == .open ? "공동 편집 나가기" : nil
    }

    // MARK: - 작은 조각

    private func sectionTitle(_ title: String, count: Int? = nil, color: Color = .clear) -> some View {
        HStack(spacing: 4) {
            Text(title)
            if let count { Text("\(count)").foregroundStyle(color) }
        }
        .font(.egBody(14, .bold))
        .foregroundStyle(Color.EG.textBody)
        .accessibilityAddTraits(.isHeader)
    }

    private func avatar(_ nickname: String, color: Color, size: CGFloat) -> some View {
        Text(String(nickname.prefix(1)))
            .font(.egBody(size > 38 ? 14 : 13, .bold))
            .foregroundStyle(Color.EG.textTitle)
            .frame(width: size, height: size)
            .background(Circle().fill(color))
            .overlay(Circle().stroke(Color.EG.outline, lineWidth: 2))
    }

    private func avatarColor(_ userId: Int64) -> Color {
        ArchiveMemberColors.color(for: userId)
    }

    private func joinedText(_ member: Collaborator) -> String {
        if member.role == .owner { return "만든 사람" }
        return shortDate(member.joinedAt).map { "\($0)에 참여" } ?? "참여 중"
    }

    /// "11.30"
    private func shortDate(_ date: Date?) -> String? {
        guard let date else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = APIDateCoding.timeZone
        let parts = calendar.dateComponents([.month, .day], from: date)
        return String(format: "%02d.%02d", parts.month ?? 0, parts.day ?? 0)
    }
}

/// 함께 꾸미는 사람 동그라미 색 — 같은 사람은 어느 화면에서나 같은 색
enum ArchiveMemberColors {
    static let palette = ["#F4A9A3", "#8CC47E", "#F9D58C", "#DDE6F0", "#E3F0DC", "#E8C7E6"]

    static func color(for userId: Int64) -> Color {
        Color(hex: palette[Int(userId % Int64(palette.count))])
    }
}
