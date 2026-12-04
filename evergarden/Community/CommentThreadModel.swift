//
//  CommentThreadModel.swift
//  evergarden
//
//  게시물 상세의 댓글 · 대댓글 (COMM-03 · COMM-11~16)
//  - 댓글은 작성 순, 커서로 이어 받아요. 각 댓글엔 답글이 앞의 3개만 미리 와요
//  - '답글 더 보기'는 처음부터 다시 받아 겹친 것은 빼고 이어 붙여요 (미리 온 답글 뒤 커서는 알 수 없어서)
//  - 아래 입력창 하나로 댓글 달기 · 답글 달기 · 고치기를 다 해요 (무엇을 하는 중인지 위에 띠로 보여 줘요)
//  - 지운 댓글은 자리가 남아 '삭제된 댓글이에요', 지운 답글은 목록에서 빠져요
//
import Foundation
import Observation

@Observable
final class CommentThreadModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 입력창이 지금 하는 일
    enum Compose: Equatable {
        case comment
        case reply(commentId: Int64, to: String)
        case editComment(commentId: Int64)
        case editReply(commentId: Int64, replyId: Int64)
    }

    /// 지우기 확인창에 띄울 대상
    enum DeleteTarget: Equatable, Identifiable {
        case comment(commentId: Int64, hasReplies: Bool)
        case reply(commentId: Int64, replyId: Int64)

        var id: String {
            switch self {
            case .comment(let id, _): "c\(id)"
            case .reply(_, let id): "r\(id)"
            }
        }
    }

    let postId: Int64
    private(set) var phase: Phase = .loading
    private(set) var comments: [PostComment] = []
    private(set) var hasNext = false
    private(set) var isLoadingMore = false
    private(set) var error: APIError?
    /// 답글을 더 받는 중인 댓글
    private(set) var loadingReplies: Set<Int64> = []

    var draft = ""
    private(set) var compose: Compose = .comment
    private(set) var isSending = false
    /// 방금 단 댓글 · 답글 — 화면이 그 자리로 스크롤해요
    private(set) var lastSentID: String?
    var transientMessage: String?

    /// 게시물의 댓글 수가 바뀌었을 때 (+1 달기 · -1 답글 지우기). 댓글을 지우면 자리가 남아 그대로예요
    @ObservationIgnored var onCountChange: (Int) -> Void = { _ in }

    static let maxLength = 500

    @ObservationIgnored private var cursor: String?
    /// 답글 이어 받기 커서. 값이 있으면 그 뒤부터, 없으면 처음부터
    @ObservationIgnored private var replyCursors: [Int64: String] = [:]
    @ObservationIgnored private let client: APIClient

    init(postId: Int64, client: APIClient = .shared) {
        self.postId = postId
        self.client = client
    }

    // MARK: - 불러오기

    func reload() async {
        if comments.isEmpty { phase = .loading }
        do {
            let first = try await client.cursorPage(.comments(postId: postId, cursor: nil))
            comments = first.items
            cursor = first.meta.nextCursor
            hasNext = first.meta.hasNext && first.meta.nextCursor != nil
            replyCursors = [:]
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if comments.isEmpty {
                error = apiError
                phase = .failed
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    func loadMore() async {
        guard hasNext, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.cursorPage(.comments(postId: postId, cursor: cursor))
            let known = Set(comments.map(\.id))
            comments += next.items.filter { !known.contains($0.id) }
            cursor = next.meta.nextCursor
            hasNext = next.meta.hasNext && next.meta.nextCursor != nil
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }

    /// 아직 안 보인 답글 수
    func hiddenReplyCount(_ comment: PostComment) -> Int {
        max(0, comment.replyCount - comment.replies.count)
    }

    func loadMoreReplies(commentId: Int64) async {
        guard !loadingReplies.contains(commentId) else { return }
        loadingReplies.insert(commentId)
        defer { loadingReplies.remove(commentId) }
        do {
            let page = try await client.cursorPage(.replies(commentId: commentId, cursor: replyCursors[commentId]))
            guard let index = comments.firstIndex(where: { $0.id == commentId }) else { return }
            let known = Set(comments[index].replies.map(\.id))
            comments[index].replies += page.items.filter { !known.contains($0.id) }
            comments[index].replies.sort { $0.replyId < $1.replyId }
            if page.meta.hasNext, let next = page.meta.nextCursor {
                replyCursors[commentId] = next
            } else {
                replyCursors[commentId] = nil
                // 다 받았으면 개수를 실제에 맞춰요 (그사이 지워진 답글이 있을 수 있어요)
                comments[index].replyCount = comments[index].replies.count
            }
        } catch let apiError as APIError {
            if apiError.code == .commentNotFound {
                await reload()
            } else if apiError.kind != .cancelled {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    // MARK: - 입력창

    func startReply(to comment: PostComment) {
        if case .reply(let id, _) = compose, id == comment.id {
            cancelCompose() // 같은 '답글 달기'를 다시 누르면 꺼요 (디자인)
            return
        }
        compose = .reply(commentId: comment.id, to: comment.author.nickname)
        if isEditing { draft = "" }
    }

    func startEdit(_ comment: PostComment) {
        compose = .editComment(commentId: comment.id)
        draft = comment.content ?? ""
    }

    func startEdit(_ reply: PostReply) {
        compose = .editReply(commentId: reply.parentCommentId, replyId: reply.id)
        draft = reply.content ?? ""
    }

    func cancelCompose() {
        if isEditing { draft = "" }
        compose = .comment
    }

    var isEditing: Bool {
        switch compose {
        case .editComment, .editReply: true
        case .comment, .reply: false
        }
    }

    private var trimmedDraft: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isOverLimit: Bool { draft.count > Self.maxLength }
    var canSend: Bool { !trimmedDraft.isEmpty && !isOverLimit && !isSending }

    func send() async {
        guard canSend else { return }
        let content = trimmedDraft
        isSending = true
        defer { isSending = false }
        do {
            switch compose {
            case .comment:
                let comment = try await client.data(.createComment(postId: postId, content: content))
                comments.append(comment)
                lastSentID = "c\(comment.id)"
                onCountChange(1)
            case .reply(let commentId, _):
                let reply = try await client.data(.createReply(commentId: commentId, content: content))
                if let index = comments.firstIndex(where: { $0.id == commentId }) {
                    // 가장 새 답글이라 끝에 붙여요. 가운데 안 받은 답글은 '더 보기'로 받을 때 id 순으로 끼워져요
                    comments[index].replies.append(reply)
                    comments[index].replyCount += 1
                }
                lastSentID = "r\(reply.id)"
                onCountChange(1)
            case .editComment(let commentId):
                let updated = try await client.data(.updateComment(id: commentId, content: content))
                if let index = comments.firstIndex(where: { $0.id == commentId }) {
                    comments[index].content = updated.content
                    comments[index].updatedAt = updated.updatedAt
                }
            case .editReply(let commentId, let replyId):
                let updated = try await client.data(.updateReply(id: replyId, content: content))
                replaceReply(commentId: commentId, replyId: replyId) { $0 = updated }
            }
            draft = ""
            compose = .comment
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            switch apiError.code {
            case .commentNotFound:
                transientMessage = "이미 지워진 댓글이에요."
                compose = .comment
                await reload()
            case .notResourceOwner:
                transientMessage = "내 댓글만 고칠 수 있어요."
            default:
                // 쓴 글은 입력창에 그대로 남겨요
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    // MARK: - 지우기

    func delete(_ target: DeleteTarget) async {
        do {
            switch target {
            case .comment(let commentId, _):
                try await client.execute(.deleteComment(id: commentId))
                markCommentDeleted(commentId)
                if compose == .editComment(commentId: commentId) { cancelCompose() }
                if case .reply(let id, _) = compose, id == commentId { cancelCompose() }
            case .reply(let commentId, let replyId):
                try await client.execute(.deleteReply(id: replyId))
                removeReply(commentId: commentId, replyId: replyId)
                if compose == .editReply(commentId: commentId, replyId: replyId) { cancelCompose() }
                onCountChange(-1)
            }
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if apiError.code == .commentNotFound {
                await reload() // 이미 지워졌으면 지금 상태로 맞춰요
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    private func markCommentDeleted(_ commentId: Int64) {
        guard let index = comments.firstIndex(where: { $0.id == commentId }) else { return }
        comments[index].status = .deleted
        comments[index].content = nil
    }

    private func removeReply(commentId: Int64, replyId: Int64) {
        guard let index = comments.firstIndex(where: { $0.id == commentId }) else { return }
        comments[index].replies.removeAll { $0.id == replyId }
        comments[index].replyCount = max(0, comments[index].replyCount - 1)
    }

    private func replaceReply(commentId: Int64, replyId: Int64, _ change: (inout PostReply) -> Void) {
        guard let index = comments.firstIndex(where: { $0.id == commentId }),
              let replyIndex = comments[index].replies.firstIndex(where: { $0.id == replyId }) else { return }
        change(&comments[index].replies[replyIndex])
    }
}
