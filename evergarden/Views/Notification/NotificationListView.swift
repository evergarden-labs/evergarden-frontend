//
//  NotificationListView.swift
//  evergarden
//
//  알림 — 디자인 캔버스 '알림' (NOTI-01)
//  마이페이지 오른쪽 위 종 버튼으로 들어와요. 최근 순, 안 읽은 알림은 진한 테두리 + 빨간 점
//  누르면 읽음, 오른쪽 위 '모두 읽음' (NOTI-04)
//  공동 편집 초대에는 수락 · 거절 (NOTI-02). 수락하면 그 아카이브로 들어가요
//  눌러 이동: 아카이브 → 아카이브 화면 (수락한 초대만), 타임캡슐 → 그 캡슐 상세(CAPSULE 탭), 경고 → 경고 안내 (NOTI-05)
//
import SwiftUI

struct NotificationListView: View {
    @State private var model = NotificationListModel()
    @State private var toast: EGToast?
    /// 거절 확인창에 띄울 초대
    @State private var declining: AppNotification?
    /// 경고 안내로 띄울 알림
    @State private var warning: AppNotification?
    @Environment(\.selectTab) private var selectTab
    @Environment(CapsuleUnlockWatcher.self) private var capsuleWatcher
    @Environment(\.dismiss) private var dismiss
    @Environment(UnreadNotifications.self) private var unread

    /// 서버 기준 안 읽은 개수. 아직 못 받아 왔으면 화면에 있는 것으로
    private var unreadCount: Int { max(unread.count, model.unreadCount) }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .egPixelBackground(.my)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task {
            model.unread = unread
            await model.loadIfNeeded()
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast, bottomInset: 32)
        .navigationDestination(item: $model.openArchive) { archive in
            ArchiveDetailView(archive: archive)
        }
        .sheet(item: $warning) { item in
            WarningNoticeSheet(notification: item)
        }
        .confirmationDialog("초대를 거절할까요?", isPresented: declineDialogShown, titleVisibility: .visible,
                            presenting: declining) { item in
            Button("거절하기", role: .destructive) {
                Task { await model.decline(item) }
            }
            Button("취소", role: .cancel) {}
        } message: { _ in
            Text("거절하면 초대가 사라져요. 다시 함께하려면 새로 초대받아야 해요.")
        }
    }

    /// 줄을 누르면 읽음으로 바꾸고 알림이 가리키는 곳으로
    private func open(_ item: AppNotification) {
        Task { await model.markRead(item) }
        if item.type == .warning || item.targetType == .sanction {
            warning = item
            return
        }
        switch item.targetType {
        case .archive:
            // 초대는 수락한 뒤에만 들어갈 수 있어요. 답하기 전에는 줄 안의 버튼으로
            if let invite = model.inviteState(of: item), invite != .answered(.accepted) { return }
            guard let archiveId = item.targetId else { return }
            Task { await model.open(archiveId: archiveId) }
        case .timeCapsule:
            // 그 캡슐 상세로. 가리키는 캡슐이 없으면 탭까지만
            if let capsuleId = item.targetId {
                capsuleWatcher.pendingCapsuleId = capsuleId
                selectTab(.timeCapsule)
            } else {
                selectTab(.timeCapsule)
            }
        case .sanction, .unknown, nil:
            break
        }
    }

    private var declineDialogShown: Binding<Bool> {
        Binding(get: { declining != nil }, set: { if !$0 { declining = nil } })
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")

            Text("알림")
                .font(.egDisplay(26))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)

            if let text = UnreadNotifications.badgeText(unreadCount) {
                Text(text)
                    .font(.egBody(13, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.EG.badge))
                    .padding(.leading, 6)
                    .accessibilityLabel("안 읽은 알림 \(unreadCount)개")
            }
            Spacer()

            if model.phase == .loaded {
                Button {
                    Task { await model.markAllRead() }
                } label: {
                    Text("모두 읽음")
                        .font(.egBody(14, .bold))
                        .foregroundStyle(unreadCount > 0 ? Color(hex: "#2F6E55") : Color.EG.textSecondary)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(unreadCount == 0 || model.isMarkingAll)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 목록

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.reload() } }, back: { dismiss() })
            }
        case .loaded:
            list
        }
    }

    /// 비었을 때도 스크롤 안에 둬서 당겨 새로고침이 돼요
    private var list: some View {
        ScrollView {
            if model.items.isEmpty {
                EGEmptyStateView(title: "아직 알림이 없어요",
                                 message: "공동 편집 초대나 타임캡슐 소식이 오면 여기에 모여요.")
                    .containerRelativeFrame(.vertical)
            }
            LazyVStack(spacing: 10) {
                ForEach(model.items) { item in
                    NotificationRow(item: item,
                                    invite: model.inviteState(of: item),
                                    onAccept: { Task { await model.accept(item) } },
                                    onDecline: { declining = item },
                                    onOpen: { open(item) })
                    .task { await model.loadMoreIfNeeded(current: item) }
                }
                if model.isLoadingMore {
                    ProgressView()
                        .tint(Color.EG.textSecondary)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .refreshable { await model.reload() }
    }
}

// MARK: - 알림 한 줄

struct NotificationRow: View {
    let item: AppNotification
    /// 공동 편집 초대면 버튼 · 결과. 다른 알림은 nil
    var invite: InviteState? = nil
    var onAccept: () -> Void = {}
    var onDecline: () -> Void = {}
    /// 줄을 눌렀을 때 (읽음 + 이동)
    var onOpen: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            summary
            if let invite {
                inviteFooter(invite)
                    .padding(.leading, 56)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(item.isRead ? Color.EG.surfaceSunken : Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(item.isRead ? Color.EG.lineSoft : Color.EG.outline, lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            if !item.isRead {
                Circle()
                    .fill(Color.EG.badge)
                    .frame(width: 10, height: 10)
                    .padding(.top, 16)
                    .padding(.trailing, 14)
                    .accessibilityHidden(true)
            }
        }
        // 안쪽 버튼(수락 · 거절)이 먼저 눌리고, 나머지 자리를 누르면 onOpen
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture(perform: onOpen)
        .accessibilityElement(children: .contain)
    }

    /// 그림 · 제목 · 내용 · 시간 (읽기 도구에는 한 덩어리 버튼으로)
    private var summary: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(item.type.iconName)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 34, height: 34)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(item.type.iconBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .lineSpacing(2)
                    .padding(.trailing, item.isRead ? 0 : 14)
                Text(item.body)
                    .font(.egBody(13))
                    .foregroundStyle(Color(hex: "#5E4636"))
                    .lineSpacing(3)
                Text(item.ago())
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.isRead ? "" : "안 읽음")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onOpen() }
    }

    @ViewBuilder
    private func inviteFooter(_ invite: InviteState) -> some View {
        switch invite {
        case .pending(let busy):
            HStack(spacing: 8) {
                Button("수락", action: onAccept)
                    .buttonStyle(InviteButtonStyle(fill: Color(hex: "#8CC47E"), text: Color(hex: "#22331C")))
                    .accessibilityLabel("초대 수락")
                Button("거절", action: onDecline)
                    .buttonStyle(InviteButtonStyle(fill: Color.EG.surface, text: Color.EG.textBody))
                    .accessibilityLabel("초대 거절")
                if busy {
                    ProgressView().tint(Color.EG.textSecondary)
                }
            }
            .disabled(busy)
        case .answered(let outcome):
            Text(outcome.label)
                .font(.egBody(13, .bold))
                .foregroundStyle(outcome == .accepted ? Color(hex: "#2F6E55") : Color.EG.textSecondary)
        }
    }
}

/// 디자인 '알림' 초대 버튼 — 높이 40 알약, 2px 테두리, 아래 3px 그림자
private struct InviteButtonStyle: ButtonStyle {
    let fill: Color
    let text: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .font(.egDisplay(15))
            .foregroundStyle(text)
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: pressed ? 0 : 3))
            .offset(y: pressed ? 3 : 0)
            .opacity(isEnabled ? 1 : 0.6)
            .contentShape(Capsule())
    }
}
