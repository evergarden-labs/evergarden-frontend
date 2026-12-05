//
//  MyPostsView.swift
//  evergarden
//
//  마이페이지 → 내 게시물 (COMM-09) — 디자인 캔버스 'MyPosts'
//  위: 뒤로 · '내 게시물' · 개수 배지 · 글쓰기(연필)
//  그 아래: 받은 좋아요 · 받은 댓글 합계
//  목록: 지역 · 시간 → 사진 → 한마디 두 줄 → 좋아요 · 댓글, 오른쪽 위 ··· (수정 · 삭제)
//  누르면 게시물 상세. 비었으면 '첫 게시물 올리기'
//
//  ⚠️ 디자인의 공유 종류 배지(코스 · 아카이브) · '수정됨'은 목록 응답(PostSummary)에 없어서 빼요
//
import SwiftUI

struct MyPostsView: View {
    @State private var model = MyPostListModel(kind: .mine)
    @State private var toast: EGToast?
    @State private var opened: PostSummary?
    @State private var menuFor: PostSummary?
    /// 확인창이 닫힌 뒤에 지우기가 불려서, 띄우는 여부와 대상을 따로 둬요
    @State private var deleteTarget: PostSummary?
    @State private var askDelete = false
    @State private var editing: PostDetail?
    @State private var showCompose = false
    @Environment(\.dismiss) private var dismiss
    private var catalog: RegionCatalog { .shared }

    var body: some View {
        VStack(spacing: 0) {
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
        .egSheet(item: $menuFor, title: { _ in nil }) { post in
            EGSheetRow("게시물 수정", systemImage: "pencil") {
                Task { await openEdit(post) }
            }
            EGSheetRow("게시물 삭제", systemImage: "trash", role: .destructive) {
                deleteTarget = post
                // 시트가 닫힌 뒤에 확인창을 띄워요 (시트 위에 겹치지 않게)
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    askDelete = true
                }
            }
            EGSheetCloseButton()
        }
        .egConfirm(isPresented: $askDelete,
                   title: "게시물을 삭제할까요?",
                   message: "커뮤니티에서 사라지고 되돌릴 수 없어요.\n공유했던 코스와 아카이브 원본은 그대로 남아요.",
                   confirmTitle: "삭제") {
            if let target = deleteTarget {
                Task {
                    if await model.delete(postId: target.postId) { toast = EGToast("게시물을 삭제했어요") }
                }
            }
        }
        .navigationDestination(item: $opened) { post in
            PostDetailView(post: post,
                           onUpdate: { model.replace($0) },
                           onDelete: { id, byMe in
                               model.remove(postId: id)
                               if byMe { toast = EGToast("게시물을 삭제했어요") }
                           })
        }
        .navigationDestination(item: $editing) { detail in
            PostEditView(original: detail.content,
                         save: { try await model.update(postId: detail.postId, content: $0) }) {
                toast = EGToast("게시물을 고쳤어요")
            }
        }
        .fullScreenCover(isPresented: $showCompose) {
            PostComposeView { posted in
                let summary = posted.summary
                model.prepend(summary)
                toast = EGToast("게시물을 올렸어요")
                opened = summary
            }
        }
    }

    private func openEdit(_ post: PostSummary) async {
        // 시트가 닫히는 동안 글 전체를 받아요
        async let wait: Void = { try? await Task.sleep(for: .milliseconds(450)) }()
        let detail = await model.detail(postId: post.postId)
        _ = await wait
        editing = detail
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

            Text("내 게시물")
                .font(.egDisplay(26))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            if model.phase == .loaded {
                Text("\(model.total)")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.greenText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.EG.greenTint))
                    .padding(.leading, 6)
                    .accessibilityLabel("\(model.total)개")
            }
            Spacer()
            Button { showCompose = true } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color.EG.buttonPrimary))
                    .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .background(Circle().fill(Color.EG.outline).offset(y: 3))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("게시물 작성")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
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
                    EGEmptyStateView(title: "아직 올린 게시물이 없어요",
                                     message: "다녀온 코스나 꾸민 아카이브를\n다른 여행자들과 나눠보세요.") {
                        Button("첫 게시물 올리기") { showCompose = true }
                            .buttonStyle(.eg(.primary, size: .medium))
                    }
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.8 }
                } else {
                    VStack(spacing: 14) {
                        totals
                        LazyVStack(spacing: 14) {
                            ForEach(model.posts) { post in
                                card(post)
                                    .task { await model.loadMoreIfNeeded(current: post) }
                            }
                            if model.isLoadingMore {
                                ProgressView().tint(Color.EG.textSecondary).padding(.vertical, 12)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 40)
                }
            }
            .refreshable { await model.load() }
        }
    }

    /// 받은 좋아요 · 받은 댓글 — 받아 온 글만 더해요. 더 있으면 '+'
    private var totals: some View {
        let more = model.hasNext ? "+" : ""
        return HStack(spacing: 8) {
            totalCard(value: "\(model.posts.reduce(0) { $0 + $1.likeCount })\(more)", label: "받은 좋아요") {
                Image(systemName: "heart.fill").foregroundStyle(Color.EG.buttonDanger)
            }
            totalCard(value: "\(model.posts.reduce(0) { $0 + $1.commentCount })\(more)", label: "받은 댓글") {
                Image(systemName: "bubble.left").foregroundStyle(Color.EG.green)
            }
        }
    }

    private func totalCard(value: String, label: String, @ViewBuilder icon: () -> some View) -> some View {
        HStack(spacing: 8) {
            icon()
                .font(.system(size: 18, weight: .semibold))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.egDisplay(20))
                    .foregroundStyle(Color.EG.textBody)
                Text(label)
                    .font(.egBody(11))
                    .foregroundStyle(Color.EG.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: "#E2D3C1"), lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private func card(_ post: PostSummary) -> some View {
        Button { opened = post } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text([regionText(post), post.createdAt.egRelative()].compactMap { $0 }.joined(separator: " · "))
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .lineLimit(1)
                    .padding(.trailing, 44)
                if let url = post.thumbnailUrl {
                    RemotePhoto(url: url)
                        .frame(height: 130)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityHidden(true)
                }
                Text(post.content)
                    .font(.egBody(14))
                    .foregroundStyle(Color.EG.textBody)
                    .lineSpacing(4)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 14) {
                    Label("좋아요 \(post.likeCount)", systemImage: "heart.fill")
                        .labelStyle(TightLabel(iconColor: Color.EG.buttonDanger))
                    Text("댓글 \(post.commentCount)")
                }
                .font(.egBody(13))
                .foregroundStyle(Color.EG.textSecondary)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.EG.surface))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .overlay(alignment: .topTrailing) {
            Button { menuFor = post } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, 4)
            .accessibilityLabel("\(regionText(post) ?? "") 게시물 메뉴")
        }
    }

    private func regionText(_ post: PostSummary) -> String? {
        guard let first = post.regions.first else { return nil }
        let name = catalog.displayName(first)
        return post.regions.count > 1 ? "\(name) 외 \(post.regions.count - 1)곳" : name
    }
}

/// 아이콘과 글자를 붙여서, 아이콘만 색을 바꿔요
struct TightLabel: LabelStyle {
    var iconColor: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(iconColor)
            configuration.title
        }
    }
}
