//
//  AuthorProfileView.swift
//  evergarden
//
//  작성자 프로필 (COMM-20) — 디자인 캔버스 'AuthorProfile'
//  - 가운데 큰 사진 · 닉네임 · '공개 게시물 n개' → 점선 → 그 사람이 올린 게시물 2열(사진 · 한마디 · ♥ · 시간)
//  - 아래로 내리면 다음 쪽을 더 받아요. 누르면 게시물 상세
//  - 탈퇴 · 차단된 회원이면(404 USER_NOT_FOUND) '볼 수 없는 프로필이에요'
//  게시물 상세의 글쓴이, 댓글 · 답글의 사진 · 닉네임에서 열어요
//
import Observation
import SwiftUI

@Observable
final class AuthorProfileModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
        /// 탈퇴했거나 볼 수 없는 회원
        case gone
    }

    let userId: Int64
    private(set) var phase: Phase = .loading
    private(set) var profile: PublicProfile?
    private(set) var posts: [PostSummary] = []
    private(set) var error: APIError?
    private(set) var hasNext = false
    private(set) var isLoadingMore = false
    private var page = 1

    @ObservationIgnored private let client: APIClient

    init(userId: Int64, client: APIClient = .shared) {
        self.userId = userId
        self.client = client
    }

    func load() async {
        if profile == nil { phase = .loading }
        do {
            async let profile = client.data(.userProfile(id: userId))
            async let first = client.page(.userPosts(id: userId, page: 1))
            let (p, f) = try await (profile, first)
            self.profile = p
            posts = f.items
            page = f.meta.page
            hasNext = f.meta.hasNext
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if error.code == .userNotFound {
                phase = .gone
            } else if profile == nil {
                self.error = error
                phase = .failed
            }
        } catch {}
    }

    func loadMore() async {
        guard hasNext, !isLoadingMore, phase == .loaded else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.page(.userPosts(id: userId, page: page + 1))
            let known = Set(posts.map(\.postId))
            posts += next.items.filter { !known.contains($0.postId) }
            page = next.meta.page
            hasNext = next.meta.hasNext
        } catch {
            // 다음 쪽은 다시 내리면 또 받아요
        }
    }

    /// 상세에서 좋아요 · 수정이 생겼어요
    func replace(_ post: PostSummary) {
        guard let index = posts.firstIndex(where: { $0.postId == post.postId }) else { return }
        posts[index] = post
    }

    /// 상세에서 지워졌어요
    func remove(postId: Int64) {
        guard posts.contains(where: { $0.postId == postId }) else { return }
        posts.removeAll { $0.postId == postId }
        if let profile {
            self.profile = PublicProfile(userId: profile.userId, nickname: profile.nickname,
                                         profileImageUrl: profile.profileImageUrl,
                                         postCount: max(0, profile.postCount - 1))
        }
    }
}

struct AuthorProfileView: View {
    @State private var model: AuthorProfileModel
    @State private var opened: PostSummary?
    @Environment(\.dismiss) private var dismiss

    init(userId: Int64) {
        _model = State(initialValue: AuthorProfileModel(userId: userId))
    }

    private let columns = [GridItem(.flexible(), spacing: 12, alignment: .top),
                           GridItem(.flexible(), spacing: 12, alignment: .top)]

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .egPixelBackground(.community)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { if model.profile == nil { await model.load() } }
        .navigationDestination(item: $opened) { post in
            PostDetailView(post: post,
                           opensAuthor: false,
                           onUpdate: { model.replace($0) },
                           onDelete: { id, _ in model.remove(postId: id) })
        }
    }

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
            }
        case .gone:
            EGEmptyStateView(title: "볼 수 없는 프로필이에요",
                             message: "탈퇴했거나 더 이상 볼 수 없는 회원이에요.") {
                Button("돌아가기") { dismiss() }
                    .buttonStyle(.eg(.secondary, size: .medium))
            }
            .frame(maxHeight: .infinity)
        case .loaded:
            if let profile = model.profile {
                ScrollView {
                    VStack(spacing: 16) {
                        profileHeader(profile)
                        posts
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                }
                .refreshable { await model.load() }
            }
        }
    }

    private func profileHeader(_ profile: PublicProfile) -> some View {
        VStack(spacing: 8) {
            MyProfileImage(url: profile.profileImageUrl, size: 92, lineWidth: 3)
                .accessibilityHidden(true)
            Text(profile.nickname)
                .font(.egDisplay(26))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Text("공개 게시물 \(profile.postCount)개")
                .font(.egBody(13))
                .foregroundStyle(Color.EG.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var posts: some View {
        VStack(spacing: 14) {
            DashedLine()
                .stroke(Color(hex: "#E2D3C1"), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .frame(height: 2)
            if model.posts.isEmpty {
                Text("아직 올린 게시물이 없어요.")
                    .font(.egBody(14))
                    .foregroundStyle(Color.EG.textSecondary)
                    .padding(.vertical, 24)
            } else {
                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(model.posts) { post in
                        Button { opened = post } label: { tile(post) }
                            .buttonStyle(.plain)
                            .onAppear {
                                if post.postId == model.posts.last?.postId {
                                    Task { await model.loadMore() }
                                }
                            }
                    }
                }
                if model.isLoadingMore {
                    ProgressView().tint(Color.EG.textSecondary)
                }
            }
        }
    }

    private func tile(_ post: PostSummary) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if let url = post.thumbnailUrl {
                    RemotePhoto(url: url)
                } else {
                    Color(hex: "#EADCCB")
                        .overlay(Image(systemName: "leaf").font(.system(size: 24)).foregroundStyle(Color.EG.textSecondary))
                }
            }
            .frame(height: 120)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))

            Text(post.content)
                .font(.egBody(13, .bold))
                .foregroundStyle(Color.EG.textBody)
                .lineSpacing(2)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("♥ \(post.likeCount) · \(post.createdAt.egRelative())")
                .font(.egBody(11))
                .foregroundStyle(Color.EG.textSecondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(post.content), 좋아요 \(post.likeCount), \(post.createdAt.egRelative())")
    }
}

/// 가로 점선
private struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}
