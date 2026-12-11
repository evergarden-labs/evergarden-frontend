//
//  PostDetailView.swift
//  evergarden
//
//  게시물 상세 (COMM-03 · COMM-17) — 디자인 캔버스 'PostDetail'
//  위: 뒤로 · 게시물 · 더보기(내 글이면 수정 · 삭제, 남의 글이면 신고)
//  본문: 글쓴이 · 지역 · 시간 → 사진 → 한마디 → 좋아요 · 댓글 수 → 공유한 코스 · 아카이브 카드
//  원본이 지워진 공유는 점선 '삭제된 …예요' 카드로 바뀌고 글은 그대로 보여요
//  그 아래 댓글 · 답글, 맨 아래 입력창 (PostCommentsView)
//
//  공유 카드를 누르면 미리보기(SharedCourseView · SharedArchiveView), 남의 글이면 카드 아래에
//  '내 일정으로 가져오기' · '이 틀로 만들기' → 시트 (ShareImportSheets). 가져오면 만든 일정 · 아카이브를 바로 열어요
//
//  글쓴이 줄 · 댓글 사진 · 닉네임을 누르면 작성자 프로필(AuthorProfileView),
//  남의 글 · 댓글 · 답글은 신고 시트(ReportSheet)
//
import SwiftUI

struct PostDetailView: View {
    /// 좋아요 · 수정이 생기면 피드 카드도 바꿔요
    let onUpdate: (PostSummary) -> Void
    /// 지워졌으면 피드에서 빼요. 내가 지웠으면 byMe = true
    let onDelete: (_ postId: Int64, _ byMe: Bool) -> Void
    /// 작성자 프로필에서 열었으면 글쓴이 줄을 눌러도 또 열지 않아요
    let opensAuthor: Bool

    @State private var model: PostDetailModel
    @State private var thread: CommentThreadModel
    /// 확인창이 닫힌 뒤에 지우기가 불려서, 띄우는 여부와 대상을 따로 둬요
    @State private var deleteTarget: CommentThreadModel.DeleteTarget?
    @State private var askDeleteComment = false
    @FocusState private var composerFocused: Bool
    @State private var toast: EGToast?
    @State private var showEdit = false
    @State private var askDelete = false
    @State private var showCourseImport = false
    @State private var showArchiveImport = false
    @State private var showCoursePreview = false
    @State private var showArchivePreview = false
    /// 가져와서 만든 것 — 시트가 닫힌 뒤 열어요
    @State private var importedTrip: TripDetail?
    @State private var importedArchive: ArchiveDetail?
    @State private var reporting: ReportTarget?
    @State private var openedAuthor: PostAuthor?
    /// 크게 볼 사진 (mediaId)
    @State private var viewerStart: Int64?
    @Environment(AppSession.self) private var appSession
    @Environment(\.dismiss) private var dismiss
    private var catalog: RegionCatalog { .shared }

    init(post: PostSummary,
         opensAuthor: Bool = true,
         onUpdate: @escaping (PostSummary) -> Void = { _ in },
         onDelete: @escaping (_ postId: Int64, _ byMe: Bool) -> Void = { _, _ in }) {
        _model = State(initialValue: PostDetailModel(preview: post))
        _thread = State(initialValue: CommentThreadModel(postId: post.postId))
        self.onUpdate = onUpdate
        self.onDelete = onDelete
        self.opensAuthor = opensAuthor
    }

    private struct PhotoStart: Identifiable {
        let id: Int64
    }

    private var isMine: Bool {
        guard let me = appSession.profile?.userId else { return false }
        return (model.detail?.author.userId ?? model.preview?.author.userId) == me
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .egPixelBackground(.community)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .disabled(model.isDeleting)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.phase == .loaded, model.detail != nil, thread.phase == .loaded {
                CommentComposer(thread: thread, focused: $composerFocused)
            }
        }
        .task {
            thread.onCountChange = { [model] delta in model.adjustCommentCount(by: delta) }
            async let detail: Void = model.load()
            async let comments: Void = thread.reload()
            _ = await (detail, comments)
        }
        .onChange(of: model.detail) { _, detail in
            if let detail { onUpdate(detail.summary) }
        }
        .fullScreenCover(item: Binding(get: { viewerStart.map(PhotoStart.init) }, set: { viewerStart = $0?.id })) { start in
            ArchiveMediaViewer(media: model.detail?.media ?? [], startId: start.id)
        }
        .onChange(of: model.phase) { _, phase in
            if phase == .deleted { onDelete(model.postId, false) }
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .onChange(of: thread.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            thread.transientMessage = nil
        }
        .egToast($toast, bottomInset: 100)
        .egConfirm(isPresented: $askDeleteComment,
                   title: deleteTitle,
                   message: deleteMessage,
                   confirmTitle: "삭제") {
            if let target = deleteTarget {
                Task { await thread.delete(target) }
            }
        }
        .egConfirm(isPresented: $askDelete,
                   title: "게시물을 삭제할까요?",
                   message: "커뮤니티에서 사라지고 되돌릴 수 없어요.\n공유한 코스 · 아카이브는 내 기록에 그대로 남아요.",
                   confirmTitle: "삭제") {
            Task { await delete() }
        }
        .egSheet(isPresented: $showCourseImport, title: "언제 떠나세요?") {
            if let course = model.detail?.sharedCourse {
                CourseImportSheet(postId: model.postId, course: course,
                                  onDone: { trip in openImported { importedTrip = trip } },
                                  onSourceGone: { Task { await model.load() } })
            }
        }
        .egSheet(isPresented: $showArchiveImport, title: "이 틀로 만들어요") {
            if let archive = model.detail?.sharedArchive {
                ArchiveImportSheet(postId: model.postId, archive: archive,
                                   onDone: { archive in openImported { importedArchive = archive } },
                                   onSourceGone: { Task { await model.load() } })
            }
        }
        .navigationDestination(isPresented: $showCoursePreview) {
            if let detail = model.detail, let course = detail.sharedCourse {
                SharedCourseView(postId: model.postId, course: course, authorName: detail.author.nickname,
                                 canImport: !isMine, onGone: { Task { await model.load() } })
            }
        }
        .navigationDestination(isPresented: $showArchivePreview) {
            if let detail = model.detail, let archive = detail.sharedArchive {
                SharedArchiveView(postId: model.postId, archive: archive, authorName: detail.author.nickname,
                                  canImport: !isMine, onGone: { Task { await model.load() } })
            }
        }
        .egSheet(item: $reporting, title: \.title) { target in
            ReportSheet(target: target) {
                toast = EGToast("신고했어요. 운영자가 검토할게요")
            }
        }
        .navigationDestination(item: $openedAuthor) { author in
            AuthorProfileView(userId: author.userId)
        }
        .navigationDestination(item: $importedTrip) { trip in
            TripDetailView(model: TripDetailModel(loaded: trip))
        }
        .navigationDestination(item: $importedArchive) { archive in
            ArchiveDetailView(archive: archive.summary)
        }
        .navigationDestination(isPresented: $showEdit) {
            if let detail = model.detail {
                PostEditView(original: detail.content, save: model.update(content:)) {
                    toast = EGToast("게시물을 고쳤어요")
                }
            }
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 0) {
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

            Spacer()
            Text("게시물")
                .font(.egDisplay(20))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()

            if model.phase == .loaded, let detail = model.detail {
                Menu {
                    if isMine {
                        Button("수정", systemImage: "pencil") { showEdit = true }
                        Button("삭제", systemImage: "trash", role: .destructive) { askDelete = true }
                    } else {
                        Button("신고", systemImage: "exclamationmark.bubble") {
                            reporting = .post(id: detail.postId, author: detail.author.nickname, excerpt: detail.content)
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color.EG.textBody)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("더보기")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 내용

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .deleted:
            EGEmptyStateView(title: "삭제된 게시물이에요", message: "작성자가 지웠거나 더 이상 볼 수 없는 글이에요.")
                .frame(maxHeight: .infinity)
        case .failed where model.detail == nil:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } })
            }
        default:
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let detail = model.detail {
                            detailBody(detail)
                        } else if let preview = model.preview {
                            previewBody(preview)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    async let detail: Void = model.load()
                    async let comments: Void = thread.reload()
                    _ = await (detail, comments)
                }
                .onChange(of: thread.lastSentID) { _, id in
                    guard let id else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
    }

    /// 상세가 오기 전 — 피드 요약으로 글만 먼저
    @ViewBuilder
    private func previewBody(_ post: PostSummary) -> some View {
        authorRow(post.author, regions: post.regions, createdAt: post.createdAt)
        if let url = post.thumbnailUrl { photos([url]) }
        contentText(post.content)
        reactions(commentCount: post.commentCount)
        ProgressView()
            .tint(Color.EG.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 12)
    }

    @ViewBuilder
    private func detailBody(_ post: PostDetail) -> some View {
        authorRow(post.author, regions: post.regions, createdAt: post.createdAt)
        if let media = post.media, !media.isEmpty {
            PostPhotoPager(media: media) { viewerStart = $0.mediaId }
        } else {
            let urls = photoURLs(post)
            if !urls.isEmpty { photos(urls) }
        }
        contentText(post.content)
        reactions(commentCount: post.commentCount)
        shares(post)
        PostCommentsSection(thread: thread,
                            commentCount: post.commentCount,
                            postAuthorId: post.author.userId,
                            myUserId: appSession.profile?.userId,
                            onDelete: { deleteTarget = $0; askDeleteComment = true },
                            onCompose: { composerFocused = true },
                            onReport: { reporting = $0 },
                            onOpenAuthor: { openedAuthor = $0 })
    }

    private var deleteTitle: String {
        if case .reply = deleteTarget { return "답글을 삭제할까요?" }
        return "댓글을 삭제할까요?"
    }

    private var deleteMessage: String {
        switch deleteTarget {
        case .comment(_, true): "달린 답글은 그대로 남고, 이 자리는 '삭제된 댓글이에요'로 보여요."
        case .comment: "되돌릴 수 없어요."
        case .reply: "되돌릴 수 없어요."
        case nil: ""
        }
    }

    @ViewBuilder
    private func authorRow(_ author: PostAuthor, regions: [RegionSummary], createdAt: Date) -> some View {
        if opensAuthor {
            Button { openedAuthor = author } label: {
                authorRowLabel(author, regions: regions, createdAt: createdAt)
            }
            .buttonStyle(.plain)
            .accessibilityHint("프로필 보기")
        } else {
            authorRowLabel(author, regions: regions, createdAt: createdAt)
        }
    }

    private func authorRowLabel(_ author: PostAuthor, regions: [RegionSummary], createdAt: Date) -> some View {
        HStack(spacing: 10) {
            MyProfileImage(url: author.profileImageUrl, size: 40, lineWidth: 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(author.nickname)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
                Text(metaText(regions: regions, createdAt: createdAt))
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// "제주 제주시 · 제주 서귀포시 · 2일 전" — 상세에서는 지역을 다 보여 줘요
    private func metaText(regions: [RegionSummary], createdAt: Date) -> String {
        (regions.map { catalog.displayName($0) } + [createdAt.egRelative()]).joined(separator: " · ")
    }

    /// 아카이브 대표 사진과 코스 사진이 다르면 두 장, 아니면 대표 한 장
    private func photoURLs(_ post: PostDetail) -> [URL] {
        let candidates = [post.sharedArchive?.coverImageUrl, post.sharedCourse?.thumbnailUrl, post.thumbnailUrl]
        var urls: [URL] = []
        for case let url? in candidates where !urls.contains(url) {
            urls.append(url)
        }
        return Array(urls.prefix(2))
    }

    private func photos(_ urls: [URL]) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                RemotePhoto(url: url)
                    .frame(height: urls.count > 1 ? 150 : 200)
                    .clipShape(UnevenRoundedRectangle(cornerRadii: corners(index, of: urls.count), style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }

    private func corners(_ index: Int, of count: Int) -> RectangleCornerRadii {
        guard count > 1 else { return .init(topLeading: 14, bottomLeading: 14, bottomTrailing: 14, topTrailing: 14) }
        return index == 0
            ? .init(topLeading: 14, bottomLeading: 14, bottomTrailing: 4, topTrailing: 4)
            : .init(topLeading: 4, bottomLeading: 4, bottomTrailing: 14, topTrailing: 14)
    }

    private func contentText(_ text: String) -> some View {
        Text(text)
            .font(.egBody(15))
            .foregroundStyle(Color.EG.textBody)
            .lineSpacing(6)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 좋아요 · 댓글 수

    private func reactions(commentCount: Int) -> some View {
        HStack(spacing: 14) {
            LikeButton(liked: model.likedByMe, count: model.likeCount) {
                Task { await model.toggleLike() }
            }
            .disabled(model.detail == nil)
            Text("댓글 \(commentCount)")
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textSecondary)
        }
    }

    // MARK: - 공유한 코스 · 아카이브

    @ViewBuilder
    private func shares(_ post: PostDetail) -> some View {
        VStack(spacing: 10) {
            if post.shareType.includesCourse {
                if let course = post.sharedCourse, !post.isCourseDeleted {
                    SharedCourseCard(course: course, regionText: courseRegionText(course),
                                     onOpen: { showCoursePreview = true },
                                     onImport: isMine ? nil : { showCourseImport = true })
                } else {
                    DeletedShareCard(title: "삭제된 여행 코스예요",
                                     message: "작성자가 원본 일정을 지워서 볼 수도, 가져올 수도 없어요. 글과 댓글은 그대로 볼 수 있어요.")
                }
            }
            if post.shareType.includesArchive {
                if let archive = post.sharedArchive, !post.isArchiveDeleted {
                    SharedArchiveCard(archive: archive,
                                      onOpen: { showArchivePreview = true },
                                      onImport: isMine ? nil : { showArchiveImport = true })
                } else {
                    DeletedShareCard(title: "삭제된 아카이브예요",
                                     message: "작성자가 원본 아카이브를 지워서 볼 수도, 틀을 가져올 수도 없어요. 글과 댓글은 그대로 볼 수 있어요.")
                }
            }
        }
    }

    private func courseRegionText(_ course: SharedCourseSummary) -> String? {
        guard let first = course.regions.first else { return nil }
        let name = catalog.displayName(first)
        return course.regions.count > 1 ? "\(name) 외 \(course.regions.count - 1)곳" : name
    }

    // MARK: - 동작

    /// 시트가 닫히는 애니메이션이 끝난 뒤 만든 화면을 열어요 (겹치면 이동이 씹혀요)
    private func openImported(_ open: @escaping () -> Void) {
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            open()
        }
    }

    private func delete() async {
        if await model.delete() {
            onDelete(model.postId, true)
            dismiss()
        }
    }
}

// MARK: - 좋아요 버튼

/// 디자인: 크림 알약 + 아래 갈색 그림자. 누르면 분홍으로 채워져요
private struct LikeButton: View {
    let liked: Bool
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: liked ? "heart.fill" : "heart")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(liked ? Color.EG.buttonDanger : Color.EG.errorLine)
                    .contentTransition(.symbolEffect(.replace))
                Text("\(count)")
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Capsule().fill(liked ? Color.EG.errorTint : Color.EG.surface))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: 3))
            .contentShape(Capsule())
            .animation(.snappy, value: liked)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("좋아요 \(count)개")
        .accessibilityValue(liked ? "누름" : "안 누름")
        .accessibilityAddTraits(liked ? [.isSelected] : [])
    }
}

// MARK: - 공유 카드

/// 코스 카드 — 누르면 미리보기, 남의 글이면 아래에 '내 일정으로 가져오기'
private struct SharedCourseCard: View {
    let course: SharedCourseSummary
    let regionText: String?
    let onOpen: () -> Void
    var onImport: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Button(action: onOpen) {
                summary
                    .padding(.trailing, 18)
                    .overlay(alignment: .trailing) { ShareOpenChevron() }
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .accessibilityHint("코스 미리보기")
            if let onImport {
                Button("내 일정으로 가져오기", systemImage: "square.and.arrow.down", action: onImport)
                    .buttonStyle(.eg(.primary, size: .small, fullWidth: true))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    private var summary: some View {
        HStack(spacing: 12) {
            ShareThumb(url: course.thumbnailUrl, symbol: "point.topleft.down.to.point.bottomright.curvepath",
                       tint: Color(hex: "#EAF3E0"), line: Color(hex: "#CFE6C6"))
            VStack(alignment: .leading, spacing: 3) {
                let meta = [regionText, TripFormatting.length(course.startDate, course.endDate), "\(course.placeCount)곳"]
                    .compactMap { $0 }.map { "· \($0)" }.joined(separator: " ")
                let metaText = Text(meta).font(.egBody(12)).foregroundColor(Color.EG.textSecondary)
                Text("\(Text("여행 코스 ").font(.egBody(15, .bold)))\(metaText)")
                    .foregroundStyle(Color.EG.textBody)
                Text(course.title)
                    .font(.egBody(13))
                    .foregroundStyle(Color(hex: "#5E4636"))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 아카이브 카드 — 누르면 미리보기, 남의 글이면 아래에 '이 틀로 내 아카이브 만들기'
private struct SharedArchiveCard: View {
    let archive: SharedArchiveSummary
    let onOpen: () -> Void
    var onImport: (() -> Void)?

    var body: some View {
        VStack(spacing: 10) {
            Button(action: onOpen) {
                summary
                    .padding(.trailing, 18)
                    .overlay(alignment: .trailing) { ShareOpenChevron() }
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain)
                .accessibilityHint("아카이브 미리보기")
            if let onImport {
                Button("이 틀로 내 아카이브 만들기", systemImage: "square.on.square", action: onImport)
                    .buttonStyle(.eg(.secondary, size: .small, fullWidth: true))
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    private var summary: some View {
        HStack(spacing: 12) {
            ShareThumb(url: archive.coverImageUrl, symbol: "photo.on.rectangle.angled",
                       tint: Color(hex: "#8E3B3B"), line: Color(hex: "#2E1D12"), symbolColor: .white)
            VStack(alignment: .leading, spacing: 3) {
                let metaText = Text("· \(archive.theme.name) · 사진·영상 \(archive.itemCount)")
                    .font(.egBody(12)).foregroundColor(Color.EG.textSecondary)
                Text("\(Text("아카이브 ").font(.egBody(15, .bold)))\(metaText)")
                    .foregroundStyle(Color.EG.textBody)
                Text("\(archive.title). 가져오면 사진은 빼고 틀만 복사돼요.")
                    .font(.egBody(13))
                    .foregroundStyle(Color(hex: "#5E4636"))
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 카드 오른쪽 '보기' 화살표
private struct ShareOpenChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color.EG.lineDashed)
            .accessibilityHidden(true)
    }
}

/// 64 정사각 썸네일. 사진이 없으면 그림 기호
private struct ShareThumb: View {
    let url: URL?
    let symbol: String
    let tint: Color
    let line: Color
    var symbolColor: Color = Color.EG.green

    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(tint)
            .overlay {
                if let url {
                    RemotePhoto(url: url)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(symbolColor)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(line, lineWidth: 2))
            .frame(width: 64, height: 64)
            .accessibilityHidden(true)
    }
}

/// 원본이 지워진 공유 (COMM-17) — 점선 카드
private struct DeletedShareCard: View {
    let title: String
    let message: String

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.EG.divider)
                .frame(width: 64, height: 64)
                .overlay {
                    Image(systemName: "trash")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Color.EG.onButtonDisabled)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textSecondary)
                Text(message)
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textPlaceholder)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surfaceSunken))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.EG.buttonDisabledLine, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
        .accessibilityElement(children: .combine)
    }
}

/// 꽉 채워 자르는 원격 사진. 실패하면 사진 기호
/// 글에 붙인 사진 (ADR-080) — 옆으로 넘기고, 누르면 크게 봐요
struct PostPhotoPager: View {
    let media: [Media]
    let onOpen: (Media) -> Void
    @State private var current: Int64?

    var body: some View {
        TabView(selection: $current) {
            ForEach(media) { item in
                Button { onOpen(item) } label: {
                    RemotePhoto(url: item.thumbnailUrl ?? item.url)
                }
                .buttonStyle(.plain)
                .tag(Optional(item.mediaId))
                .accessibilityLabel("사진 \((media.firstIndex(of: item) ?? 0) + 1) / \(media.count), 크게 보기")
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if media.count > 1 {
                Text("\((media.firstIndex { $0.mediaId == current } ?? 0) + 1) / \(media.count)")
                    .font(.egBody(12, .bold))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(.black.opacity(0.45)))
                    .padding(10)
                    .accessibilityHidden(true)
            }
        }
        .onAppear { if current == nil { current = media.first?.mediaId } }
    }
}

struct RemotePhoto: View {
    let url: URL

    var body: some View {
        Color.EG.surfaceMuted
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else if phase.error != nil {
                        Image(systemName: "photo")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.EG.textSecondary)
                    }
                }
            }
            .clipped()
    }
}
