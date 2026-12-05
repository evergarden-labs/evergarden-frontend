//
//  PostCommentsView.swift
//  evergarden
//
//  게시물 상세 아래 댓글 (디자인 캔버스 'PostDetail' 댓글 부분)
//  - 머리: 점선 구분 → '댓글' + 개수 배지
//  - 댓글 카드: 사진 · 닉네임 · (글쓴이면 '작성자') · 시간 · 수정됨 → 본문 → 답글 달기 · (내 것) 수정 · 삭제 · (남의 것) 신고
//    내 댓글은 연두 카드. 지운 댓글은 점선 '삭제된 댓글이에요'
//  - 답글: 왼쪽 세로줄로 들여 쓴 작은 카드. 안 보인 답글이 있으면 '답글 N개 더 보기'
//  - 아래 입력창: 답글 · 고치기 중이면 위에 띠 (× 로 취소)
//
//  - 사진 · 닉네임을 누르면 그 사람 프로필(AuthorProfileView)
//
import SwiftUI

struct PostCommentsSection: View {
    @Bindable var thread: CommentThreadModel
    let commentCount: Int
    /// 게시물 글쓴이 — '작성자' 배지
    let postAuthorId: Int64
    let myUserId: Int64?
    let onDelete: (CommentThreadModel.DeleteTarget) -> Void
    /// 답글 달기 · 고치기를 누르면 입력창에 커서를 줘요
    let onCompose: () -> Void
    /// 남의 댓글 · 답글 '신고'
    let onReport: (ReportTarget) -> Void
    /// 사진 · 이름을 누르면 그 사람 프로필
    let onOpenAuthor: (PostAuthor) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            switch thread.phase {
            case .loading:
                ProgressView()
                    .tint(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            case .failed:
                VStack(spacing: 10) {
                    Text("댓글을 불러오지 못했어요.")
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.textSecondary)
                    Button("다시 시도") { Task { await thread.reload() } }
                        .buttonStyle(.eg(.secondary, size: .small))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            case .loaded:
                if thread.comments.isEmpty {
                    Text("아직 댓글이 없어요. 첫 댓글을 남겨 보세요.")
                        .font(.egBody(14))
                        .foregroundStyle(Color.EG.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(thread.comments) { comment in
                            commentBlock(comment)
                        }
                    }
                    if thread.hasNext {
                        moreButton("댓글 더 보기", loading: thread.isLoadingMore) {
                            Task { await thread.loadMore() }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("댓글")
                .font(.egDisplay(20))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Text("\(commentCount)")
                .font(.egBody(13, .bold))
                .foregroundStyle(Color.EG.greenText)
                .padding(.horizontal, 10)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.EG.greenTint))
                .accessibilityLabel("\(commentCount)개")
        }
        .padding(.top, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            Line()
                .stroke(Color.EG.lineSoft, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                .frame(height: 2)
        }
        .padding(.top, 10)
    }

    // MARK: - 댓글 한 덩어리 (댓글 + 답글)

    @ViewBuilder
    private func commentBlock(_ comment: PostComment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if comment.isDeleted {
                deletedCard
            } else {
                commentCard(comment)
            }
            let hidden = thread.hiddenReplyCount(comment)
            if !comment.replies.isEmpty || hidden > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(comment.replies) { reply in
                        replyCard(reply)
                            .id("r\(reply.id)")
                    }
                    if hidden > 0 {
                        moreButton("답글 \(hidden)개 더 보기", loading: thread.loadingReplies.contains(comment.id)) {
                            Task { await thread.loadMoreReplies(commentId: comment.id) }
                        }
                    }
                }
                .padding(.leading, 16)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color.EG.lineMuted).frame(width: 3)
                }
                .padding(.leading, 20)
            }
        }
        .id("c\(comment.id)")
    }

    private func commentCard(_ comment: PostComment) -> some View {
        let mine = comment.author.userId == myUserId
        let replying = thread.compose == .reply(commentId: comment.id, to: comment.author.nickname)
        return HStack(alignment: .top, spacing: 10) {
            authorButton(comment.author) {
                MyProfileImage(url: comment.author.profileImageUrl, size: 40, lineWidth: 2)
            }
            VStack(alignment: .leading, spacing: 4) {
                nameRow(comment.author, createdAt: comment.createdAt, edited: comment.isEdited, small: false)
                Text(comment.content ?? "")
                    .font(.egBody(14))
                    .foregroundStyle(Color.EG.textBody)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 2) {
                    actionButton(replying ? "답글 다는 중" : "답글 달기", systemImage: "arrowshape.turn.up.left",
                                 color: replying ? Color.EG.green : Color.EG.textSecondary) {
                        thread.startReply(to: comment)
                        if thread.compose != .comment { onCompose() }
                    }
                    if mine {
                        actionButton("수정", color: Color.EG.textSecondary) {
                            thread.startEdit(comment)
                            onCompose()
                        }
                        actionButton("삭제", color: Color.EG.errorEmphasis) {
                            onDelete(.comment(commentId: comment.id, hasReplies: comment.replyCount > 0))
                        }
                    } else {
                        actionButton("신고", color: Color.EG.textSecondary) {
                            onReport(.comment(id: comment.id, author: comment.author.nickname,
                                              excerpt: comment.content ?? ""))
                        }
                    }
                }
                .padding(.leading, -8)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(mine ? Color(hex: "#F4FAEF") : Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(mine ? Color(hex: "#BFD9B0") : Color.EG.lineSoft, lineWidth: 2))
    }

    private var deletedCard: some View {
        HStack(spacing: 8) {
            Image(systemName: "minus.circle")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityHidden(true)
            Text("삭제된 댓글이에요")
                .font(.egBody(13))
        }
        .foregroundStyle(Color.EG.textPlaceholder)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surfaceMuted))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.EG.lineMuted, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
    }

    private func replyCard(_ reply: PostReply) -> some View {
        let mine = reply.author.userId == myUserId
        return HStack(alignment: .top, spacing: 8) {
            authorButton(reply.author) {
                MyProfileImage(url: reply.author.profileImageUrl, size: 32, lineWidth: 2)
            }
            VStack(alignment: .leading, spacing: 3) {
                nameRow(reply.author, createdAt: reply.createdAt, edited: reply.isEdited, small: true)
                Text(reply.content ?? "")
                    .font(.egBody(14))
                    .foregroundStyle(Color.EG.textBody)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 2) {
                    if mine {
                        actionButton("수정", color: Color.EG.textSecondary, height: 28) {
                            thread.startEdit(reply)
                            onCompose()
                        }
                        actionButton("삭제", color: Color.EG.errorEmphasis, height: 28) {
                            onDelete(.reply(commentId: reply.parentCommentId, replyId: reply.id))
                        }
                    } else {
                        actionButton("신고", color: Color.EG.textSecondary, height: 28) {
                            onReport(.reply(id: reply.id, author: reply.author.nickname,
                                            excerpt: reply.content ?? ""))
                        }
                    }
                }
                .padding(.leading, -8)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(mine ? Color(hex: "#F4FAEF") : Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(mine ? Color(hex: "#BFD9B0") : Color.EG.lineSoft, lineWidth: 2))
        // 세로줄에서 카드로 이어지는 짧은 가로줄 (디자인)
        .overlay(alignment: .topLeading) {
            Rectangle().fill(Color.EG.lineMuted)
                .frame(width: 14, height: 3)
                .offset(x: -16, y: 20)
                .accessibilityHidden(true)
        }
    }

    /// 사진을 누르면 그 사람 프로필
    private func authorButton(_ author: PostAuthor, @ViewBuilder label: () -> some View) -> some View {
        Button { onOpenAuthor(author) } label: { label() }
            .buttonStyle(.plain)
            .accessibilityLabel("\(author.nickname) 프로필")
    }

    private func nameRow(_ author: PostAuthor, createdAt: Date, edited: Bool, small: Bool) -> some View {
        HStack(spacing: 6) {
            Button { onOpenAuthor(author) } label: {
                Text(author.nickname)
                    .font(.egBody(small ? 13 : 14, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .accessibilityHint("프로필 보기")
            if author.userId == postAuthorId {
                Text("작성자")
                    .font(.egBody(small ? 10 : 11, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .padding(.horizontal, small ? 7 : 8)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(Color.EG.buttonPrimary))
            }
            Text(createdAt.egRelative() + (edited ? " · 수정됨" : ""))
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textPlaceholder)
                .lineLimit(1)
        }
    }

    private func actionButton(_ title: String, systemImage: String? = nil, color: Color,
                              height: CGFloat = 32, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 12, weight: .bold))
                }
                Text(title)
            }
            .font(.egBody(12, .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .frame(minHeight: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func moreButton(_ title: String, loading: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if loading {
                    ProgressView().tint(Color.EG.textSecondary)
                } else {
                    Text(title)
                }
            }
            .font(.egBody(13, .bold))
            .foregroundStyle(Color.EG.textSecondary)
            .padding(.horizontal, 18)
            .frame(height: 40)
            .background(Capsule().fill(Color.EG.surface))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: 3))
        }
        .buttonStyle(.plain)
        .disabled(loading)
    }
}

/// 가로 점선용
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
    }
}

// MARK: - 아래 입력창

struct CommentComposer: View {
    @Bindable var thread: CommentThreadModel
    var focused: FocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 8) {
            if let banner {
                HStack(spacing: 6) {
                    Image(systemName: banner.icon)
                        .font(.system(size: 13, weight: .bold))
                    Text(banner.text)
                        .font(.egBody(13))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(1)
                    Button {
                        thread.cancelCompose()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(thread.isEditing ? "고치기 취소" : "답글 취소")
                }
                .foregroundStyle(Color.EG.greenText)
                .padding(.leading, 12)
                .padding(.trailing, 4)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.greenTint))
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("댓글", text: $thread.draft,
                          prompt: Text(placeholder).foregroundStyle(Color.EG.textPlaceholder),
                          axis: .vertical)
                    .font(.egBody(15))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(1...4)
                    .focused(focused)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.EG.surfaceMuted))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(thread.isOverLimit ? Color.EG.errorLine : Color.EG.lineMuted, lineWidth: 2))
                    .accessibilityLabel("댓글 입력")
                Button {
                    Task { await thread.send() }
                } label: {
                    if thread.isSending {
                        ProgressView().tint(Color.EG.onButtonDisabled)
                    } else {
                        Text(thread.isEditing ? "저장" : "등록")
                    }
                }
                .buttonStyle(.eg(.primary, size: .medium))
                .disabled(!thread.canSend)
            }
            if thread.draft.count > CommentThreadModel.maxLength - 50 {
                Text("\(thread.draft.count)/\(CommentThreadModel.maxLength)")
                    .font(.egCaption)
                    .monospacedDigit()
                    .foregroundStyle(thread.isOverLimit ? Color.EG.errorText : Color.EG.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) {
            Rectangle().fill(Color.EG.lineSoft).frame(height: 2)
        }
    }

    private var placeholder: String {
        switch thread.compose {
        case .comment: "댓글을 남겨보세요"
        case .reply: "답글을 남겨보세요"
        case .editComment, .editReply: "고칠 내용을 써 주세요"
        }
    }

    private var banner: (icon: String, text: AttributedString)? {
        switch thread.compose {
        case .comment:
            return nil
        case .reply(_, let name):
            var bold = AttributedString(name)
            bold.font = .egBody(13, .bold)
            return ("arrowshape.turn.up.left", bold + AttributedString("님에게 답글 남기는 중"))
        case .editComment:
            return ("pencil", AttributedString("댓글 고치는 중"))
        case .editReply:
            return ("pencil", AttributedString("답글 고치는 중"))
        }
    }
}
