//
//  MyPageView.swift
//  evergarden
//
//  마이페이지 (MY-01) — 디자인 캔버스 '마이페이지'
//  위: 정원 그림 + 종 버튼(알림 · 안 읽은 개수) → 프로필(사진 · 닉네임 · 로그인 방식 · 프로필 수정)
//  가운데: 기록 현황 카드 4개 (기록 · 정원 · 커뮤니티 · 타임캡슐). 타임캡슐 카드는 CAPSULE 탭으로
//  아래: 메뉴 (내 게시물 · 좋아요한 게시물 · 알림 설정 · 로그아웃 · 회원 탈퇴)
//
import SwiftUI

struct MyPageView: View {
    @State private var model = MyPageModel()
    @State private var toast: EGToast?
    @State private var isSigningOut = false
    @Environment(AppSession.self) private var appSession
    @Environment(UnreadNotifications.self) private var unread
    @Environment(\.selectTab) private var selectTab

    var body: some View {
        NavigationStack {
            content
                .egPixelBackground(.my)
                .toolbar(.hidden, for: .navigationBar)
        }
        .task { await model.load() }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } })
            }
        case .loaded:
            if let profile = model.profile {
                page(profile)
            }
        }
    }

    private func page(_ profile: MyProfile) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                profileRow(profile)
                    .padding(.horizontal, 20)
                    .padding(.top, -40)
                MyStatsGrid(stats: profile.stats, onCapsule: { selectTab(.timeCapsule) })
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                menu(profile)
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .padding(.bottom, 120) // 하단 탭 바에 가리지 않게
            }
        }
        .ignoresSafeArea(edges: .top)
        .refreshable { await model.load() }
    }

    // MARK: - 위: 정원 그림 + 종

    private var header: some View {
        Image("mypage_header")
            .resizable()
            .interpolation(.none)
            .scaledToFill()
            .frame(height: 190, alignment: .init(horizontal: .center, vertical: .center))
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [Color.EG.background.opacity(0), Color.EG.background],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 64)
            }
            .overlay(alignment: .topTrailing) {
                bell
                    .padding(.trailing, 16)
                    .padding(.top, 60)
            }
            .accessibilityElement(children: .contain)
    }

    private var bell: some View {
        NavigationLink {
            NotificationListView()
        } label: {
            Image(systemName: "bell")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color.EG.textBody)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.EG.surface))
                .overlay(Circle().stroke(Color.EG.outline, lineWidth: 2))
                .background(Circle().fill(Color.EG.outline).offset(y: 3))
                .overlay(alignment: .topTrailing) {
                    if let badge = unread.badgeText {
                        EGCountBadge(text: badge)
                            .offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("알림")
        .accessibilityValue(unread.badgeText.map { "안 읽은 알림 \($0)개" } ?? "")
    }

    // MARK: - 프로필

    private func profileRow(_ profile: MyProfile) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            MyProfileImage(url: profile.profileImageUrl, size: 88)

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.nickname)
                    .font(.egDisplay(24))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let label = model.signInLabel {
                    Text(label)
                        .font(.egBody(13))
                        .foregroundStyle(Color.EG.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, -4)

            // 프로필 수정 (MY-02). 저장하면 기록 현황까지 새로 받아요
            NavigationLink {
                ProfileEditView(profile: profile, signInLabel: model.signInLabel) { _ in
                    model.transientMessage = "프로필을 바꿨어요"
                    Task { await model.load() }
                }
            } label: {
                Text("프로필 수정")
            }
            .buttonStyle(SmallPillButtonStyle())
            .padding(.bottom, 4)
        }
    }

    // MARK: - 메뉴

    private func menu(_ profile: MyProfile) -> some View {
        VStack(spacing: 0) {
            // 내 게시물 (COMM-09) · 좋아요한 게시물 (COMM-08)
            NavigationLink {
                MyPostsView()
            } label: {
                MenuRow(title: "내 게시물")
            }
            .buttonStyle(.plain)

            Divider().overlay(Color(hex: "#EADCCB"))

            NavigationLink {
                LikedPostsView()
            } label: {
                MenuRow(title: "좋아요한 게시물")
            }
            .buttonStyle(.plain)

            Divider().overlay(Color(hex: "#EADCCB"))

            NavigationLink {
                NotificationSettingsView()
            } label: {
                MenuRow(title: "알림 설정")
            }
            .buttonStyle(.plain)

            Divider().overlay(Color(hex: "#EADCCB"))

            Button {
                Task {
                    isSigningOut = true
                    await appSession.signOut()
                    isSigningOut = false
                }
            } label: {
                MenuRow(title: "로그아웃", isLoading: isSigningOut, showsChevron: false)
            }
            .buttonStyle(.plain)
            .disabled(isSigningOut)

            Divider().overlay(Color(hex: "#EADCCB"))

            // 회원 탈퇴 (AUTH-04). 30일 안에는 같은 소셜 계정으로 복구 (ADR-054)
            NavigationLink {
                WithdrawView(profile: profile)
            } label: {
                MenuRow(title: "회원 탈퇴", hint: "30일 안에 복구 가능", color: Color.EG.errorEmphasis)
            }
            .buttonStyle(.plain)
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 2))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - 프로필 사진

/// 동그란 프로필 사진. 사진이 없으면 요정 그림 (디자인 기본 이미지)
struct MyProfileImage: View {
    let url: URL?
    var size: CGFloat = 88
    /// 테두리 두께 (커뮤니티 글쓴이처럼 작게 쓸 때는 2)
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle().fill(Color.EG.greenTint)
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        fairy
                    }
                }
            } else {
                fairy
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: lineWidth))
        .accessibilityLabel("프로필 이미지")
    }

    private var fairy: some View {
        Image("mascot_fairy")
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: size * 78 / 88)
            .offset(y: size * 10 / 88)
            .frame(width: size, height: size, alignment: .top)
    }
}

// MARK: - 기록 현황

private struct MyStatsGrid: View {
    let stats: MyStats?
    let onCapsule: () -> Void

    var body: some View {
        let s = stats
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                card(title: "기록") {
                    numbers([(s?.archiveCount, "아카이브"), (s?.tripCount, "일정"), (s?.visitedRegionCount, "방문 지역")])
                }
                card(title: "정원") { garden }
            }
            GridRow {
                card(title: "커뮤니티") {
                    numbers([(s?.postCount, "게시물"), (s?.receivedLikeCount, "받은 좋아요")])
                }
                Button(action: onCapsule) {
                    card(title: "타임캡슐", titleColor: Color(hex: "#7A4E0E"),
                         fill: Color.EG.warningTint, border: Color.EG.outline) {
                        numbers([(s?.sealedCapsuleCount, "봉인 중"), (s?.unlockableCapsuleCount, "열 수 있음")],
                                highlightLast: (s?.unlockableCapsuleCount ?? 0) > 0)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("타임캡슐 탭으로 가요")
            }
        }
    }

    private var garden: some View {
        let unlocked = stats?.gardenUnlockedCount ?? 0
        let total = max(stats?.gardenTotalCount ?? 0, 1)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(unlocked)").font(.egDisplay(22))
                Text("/ \(stats?.gardenTotalCount ?? 0) 해금")
                    .font(.egDisplay(14))
                    .foregroundStyle(Color.EG.textSecondary)
            }
            GeometryReader { proxy in
                Capsule().fill(Color(hex: "#EADCCB"))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Color(hex: "#8CC47E"))
                            .frame(width: proxy.size.width * min(1, Double(unlocked) / Double(total)))
                    }
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            }
            .frame(height: 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("정원 \(stats?.gardenTotalCount ?? 0)개 중 \(unlocked)개 해금")
    }

    private func numbers(_ items: [(Int?, String)], highlightLast: Bool = false) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                VStack(spacing: 0) {
                    Text(item.0.map(String.init) ?? "–")
                        .font(.egDisplay(22))
                        .foregroundStyle(highlightLast && index == items.count - 1 ? Color(hex: "#A0521A") : Color.EG.textBody)
                    Text(item.1)
                        .font(.egBody(11))
                        .foregroundStyle(Color.EG.textBody)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func card(title: String, titleColor: Color = Color(hex: "#2F6E55"),
                      fill: Color = Color.EG.surface, border: Color = Color.EG.lineSoft,
                      @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.egBody(13, .bold))
                .foregroundStyle(titleColor)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(border, lineWidth: 2))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - 작은 부품

private struct MenuRow: View {
    let title: String
    /// 오른쪽 작은 안내 ("30일 안에 복구 가능")
    var hint: String? = nil
    var isLoading = false
    var showsChevron = true
    var color: Color = Color.EG.textBody

    var body: some View {
        HStack {
            Text(title)
                .font(.egBody(15, .medium))
                .foregroundStyle(color)
            Spacer()
            if let hint {
                Text(hint)
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
            }
            if isLoading {
                ProgressView().tint(Color.EG.textSecondary)
            } else if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.EG.textSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }
}

/// 디자인 '프로필 수정' 버튼 — 높이 40 알약, 크림 바탕, 2px 테두리, 아래 3px 그림자
private struct SmallPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.egBody(13, .bold))
            .foregroundStyle(Color.EG.textBody)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Capsule().fill(Color.EG.surface))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: configuration.isPressed ? 0 : 3))
            .offset(y: configuration.isPressed ? 3 : 0)
    }
}

#Preview {
    MyPageView()
        .environment(AppSession())
        .environment(UnreadNotifications())
        .environment(CapsuleUnlockWatcher())
}
