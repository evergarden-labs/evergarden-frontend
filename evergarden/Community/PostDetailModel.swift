//
//  PostDetailModel.swift
//  evergarden
//
//  게시물 상세 상태 (COMM-03 · COMM-05 · COMM-06 · COMM-07 · COMM-19)
//  - 피드에서 받은 요약을 먼저 보여 주고, 상세가 오면 바꿔 끼워요 (공유 코스 · 아카이브는 상세에만 있어요)
//  - 좋아요는 누르자마자 바뀌고, 실패하면 되돌려요. 이미 눌렀다/안 눌렀다(409)는 서버 상태에 맞춰요
//  - 지워진 게시물(404)이면 '삭제된 게시물' 화면으로
//
import Foundation
import Observation

@Observable
final class PostDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
        /// 게시물이 지워졌어요 (404 POST_NOT_FOUND)
        case deleted
    }

    let postId: Int64
    private(set) var phase: Phase = .loading
    /// 상세가 오기 전까지 피드 요약으로 보여 줘요
    private(set) var preview: PostSummary?
    private(set) var detail: PostDetail?
    private(set) var error: APIError?
    private(set) var isTogglingLike = false
    private(set) var isDeleting = false
    var transientMessage: String?

    static let maxContentLength = 2000

    @ObservationIgnored private let client: APIClient

    init(preview: PostSummary, client: APIClient = .shared) {
        postId = preview.postId
        self.preview = preview
        self.client = client
    }

    /// 지금 보여 줄 좋아요 상태 (상세 → 요약 순)
    var likeCount: Int { detail?.likeCount ?? preview?.likeCount ?? 0 }
    var likedByMe: Bool { detail?.likedByMe ?? preview?.likedByMe ?? false }

    // MARK: - 불러오기

    func load() async {
        if detail == nil { phase = .loading }
        do {
            detail = try await client.data(.post(id: postId))
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if apiError.code == .postNotFound {
                phase = .deleted
            } else if detail == nil {
                error = apiError
                phase = .failed
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    // MARK: - 좋아요

    func toggleLike() async {
        guard var current = detail, !isTogglingLike else { return }
        let wasLiked = current.likedByMe
        isTogglingLike = true
        defer { isTogglingLike = false }

        // 먼저 바꿔 보여 줘요
        current.likedByMe.toggle()
        current.likeCount = max(0, current.likeCount + (wasLiked ? -1 : 1))
        detail = current

        do {
            let result = try await client.data(wasLiked ? .unlikePost(id: postId) : .likePost(id: postId))
            detail?.likeCount = result.likeCount
            detail?.likedByMe = result.likedByMe
        } catch let apiError as APIError {
            if apiError.code == .alreadyLiked || apiError.code == .notLiked {
                // 다른 기기에서 이미 바뀐 상태 — 숫자까지 맞추려고 다시 받아요
                await load()
                return
            }
            if apiError.code == .postNotFound {
                phase = .deleted
                return
            }
            // 되돌려요
            detail?.likedByMe = wasLiked
            detail?.likeCount = max(0, (detail?.likeCount ?? 0) + (wasLiked ? 1 : -1))
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
        } catch {}
    }

    /// 댓글을 달거나 답글을 지웠을 때 (피드 카드도 이걸로 바뀌어요)
    func adjustCommentCount(by delta: Int) {
        guard var current = detail else { return }
        current.commentCount = max(0, current.commentCount + delta)
        detail = current
    }

    // MARK: - 수정 · 삭제 (내 글)

    /// 본문 고치기. 성공하면 상세를 바꿔 끼워요. 실패하면 오류를 던져요 (수정 화면이 보여 줘요)
    func update(content: String) async throws {
        detail = try await client.data(.updatePost(id: postId, content: content))
    }

    /// 성공하면 true
    func delete() async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await client.execute(.deletePost(id: postId))
            return true
        } catch let apiError as APIError {
            if apiError.code == .postNotFound { return true } // 이미 지워졌으면 지운 셈
            if apiError.kind != .cancelled { transientMessage = apiError.userMessage }
            return false
        } catch {
            return false
        }
    }
}
