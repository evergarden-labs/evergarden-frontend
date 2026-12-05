//
//  LikedPostsView.swift
//  evergarden
//
//  마이페이지 → 좋아요한 게시물 (COMM-08 · COMM-19) — 디자인 캔버스 'LikedPosts'
//  위: 뒤로 · '좋아요한 게시물' · ♥ 개수 → '최근에 좋아요한 순서예요…'
//  목록: 왼쪽 사진(없으면 빈 지도) · 글쓴이 · 지역 · 한마디 두 줄 · 좋아요 · 댓글, 오른쪽 위 하트
//  하트를 누르면 바로 빠지고 '좋아요를 취소했어요 · 되돌리기' 토스트
//  누르면 게시물 상세. 비었으면 '커뮤니티 둘러보기'(커뮤니티 탭으로)
//
//  ⚠️ 디자인의 공유 종류 배지 · 좋아요한 날짜는 목록 응답(PostSummary)에 없어서 빼요
//
import SwiftUI

struct LikedPostsView: View {
    @State private var model = MyPostListModel(kind: .liked)
    @State private var toast: EGToast?
    @State private var opened: PostSummary?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.selectTab) private var selectTab
    private var catalog: RegionCatalog { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            content
        }
        .egPixelBackground(.my)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task {
            if model.posts.isEmpty { await model.load() }
            await catalog.loadIfNeeded()
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast, bottomInset: 24)
        .navigationDestination(item: $opened) { post in
            PostDetailView(post: post,
                           onUpdate: { model.replace($0) },
                           onDelete: { id, _ in model.remove(postId: id) })
        }
    }

    // MARK: - 머리

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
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

                Text("좋아요한 게시물")
                    .font(.egDisplay(26))
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
                if model.phase == .loaded {
                    Label("\(model.total)", systemImage: "heart.fill")
                        .labelStyle(TightLabel(iconColor: Color.EG.buttonDanger))
                        .font(.egBody(13, .bold))
                        .foregroundStyle(Color(hex: "#A8443B"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "#FBE1DD")))
                        .padding(.leading, 6)
                        .accessibilityLabel("\(model.total)개")
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 6)

            if model.phase == .loaded, !model.posts.isEmpty {
                Text("최근에 좋아요한 순서예요. 하트를 다시 누르면 목록에서 빠져요.")
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textSecondary)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 14)
            }
        }
    }

    // MARK: - 내용

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
            }
        case .loaded:
            ScrollView {
                if model.posts.isEmpty {
                    EGEmptyStateView(title: "아직 좋아요한 게시물이 없어요",
                                     message: "마음에 드는 여행 기록에 하트를 눌러보세요.") {
                        Button("커뮤니티 둘러보기") { selectTab(.community) }
                            .buttonStyle(.eg(.primary, size: .medium))
                    }
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.8 }
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(model.posts) { post in
                            row(post)
                                .task { await model.loadMoreIfNeeded(current: post) }
                        }
                        if model.isLoadingMore {
                            ProgressView().tint(Color.EG.textSecondary).padding(.vertical, 12)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                }
            }
            .refreshable { await model.load() }
        }
    }

    private func row(_ post: PostSummary) -> some View {
        Button { opened = post } label: {
            HStack(alignment: .top, spacing: 12) {
                thumbnail(post)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        MyProfileImage(url: post.author.profileImageUrl, size: 24, lineWidth: 1.5)
                            .accessibilityHidden(true)
                        Text(post.author.nickname)
                            .font(.egBody(13, .bold))
                            .foregroundStyle(Color.EG.textBody)
                            .lineLimit(1)
                        if let region = regionText(post) {
                            Text(region)
                                .font(.egBody(12))
                                .foregroundStyle(Color(hex: "#8C7360"))
                                .lineLimit(1)
                        }
                    }
                    Text(post.content)
                        .font(.egBody(14))
                        .foregroundStyle(Color.EG.textBody)
                        .lineSpacing(3)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 10) {
                        Text("좋아요 \(post.likeCount)")
                        Text("댓글 \(post.commentCount)")
                        Spacer(minLength: 0)
                        Text(post.createdAt.egRelative())
                            .foregroundStyle(Color(hex: "#8C7360"))
                    }
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                }
            }
            .padding(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 56))
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.EG.surface))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .topTrailing) {
            Button { Task { await unlike(post) } } label: {
                Image(systemName: "heart.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.EG.buttonDanger)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color(hex: "#FBE1DD")))
                    .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .background(Circle().fill(Color.EG.outline).offset(y: 3))
            }
            .buttonStyle(.plain)
            .padding(10)
            .accessibilityLabel("\(post.author.nickname)님 게시물 좋아요 취소")
        }
    }

    private func thumbnail(_ post: PostSummary) -> some View {
        Group {
            if let url = post.thumbnailUrl {
                RemotePhoto(url: url)
            } else {
                Color(hex: "#F1E8DB")
                    .overlay(Image(systemName: "map").font(.system(size: 26)).foregroundStyle(Color(hex: "#B9A894")))
            }
        }
        .frame(width: 92, height: 92)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: "#E2D3C1"), lineWidth: 2))
        .accessibilityHidden(true)
    }

    private func unlike(_ post: PostSummary) async {
        guard let index = await model.unlike(post) else { return }
        toast = EGToast("좋아요를 취소했어요", actionTitle: "되돌리기") {
            Task { await model.relike(post, at: index) }
        }
    }

    private func regionText(_ post: PostSummary) -> String? {
        guard let first = post.regions.first else { return nil }
        let name = catalog.displayName(first)
        return post.regions.count > 1 ? "\(name) 외 \(post.regions.count - 1)곳" : name
    }
}
