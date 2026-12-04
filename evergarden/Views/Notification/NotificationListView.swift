//
//  NotificationListView.swift
//  evergarden
//
//  알림 — 디자인 캔버스 '알림' (NOTI-01)
//  마이페이지 오른쪽 위 종 버튼으로 들어와요. 최근 순, 안 읽은 알림은 진한 테두리 + 빨간 점
//  누르면 읽음, 오른쪽 위 '모두 읽음' (NOTI-04)
//
import SwiftUI

struct NotificationListView: View {
    @State private var model = NotificationListModel()
    @State private var toast: EGToast?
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

            if unreadCount > 0 {
                Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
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
                    Button {
                        Task { await model.markRead(item) }
                    } label: {
                        NotificationRow(item: item)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(item.isRead ? "" : "누르면 읽음으로 바뀌어요")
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

    var body: some View {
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
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.isRead ? "" : "안 읽음")
    }
}
