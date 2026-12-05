//
//  MyPostListModel.swift
//  evergarden
//
//  마이페이지의 '내 게시물'(COMM-09) · '좋아요한 게시물'(COMM-08) 목록
//  - 번호 방식으로 받고, 끝에 닿으면 다음 쪽을 더 받아요
//  - 내 게시물: 메뉴에서 고치기(상세를 받아 온 글 전체로) · 지우기
//  - 좋아요한 게시물: 하트를 다시 누르면 바로 빠지고, 토스트에서 되돌릴 수 있어요
//
import Foundation
import Observation

@Observable
final class MyPostListModel {
    enum Kind {
        case mine
        case liked
    }

    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    let kind: Kind
    private(set) var phase: Phase = .loading
    private(set) var posts: [PostSummary] = []
    /// 전체 개수 (머리 배지)
    private(set) var total = 0
    private(set) var hasNext = false
    private(set) var isLoadingMore = false
    private(set) var error: APIError?
    var transientMessage: String?
    private var page = 1

    @ObservationIgnored private let client: APIClient

    init(kind: Kind, client: APIClient = .shared) {
        self.kind = kind
        self.client = client
    }

    private func request(page: Int) -> APIRequest<[PostSummary], PageMeta> {
        switch kind {
        case .mine: .myPosts(page: page)
        case .liked: .myLikedPosts(page: page)
        }
    }

    func load() async {
        if posts.isEmpty { phase = .loading }
        do {
            let first = try await client.page(request(page: 1))
            posts = first.items
            apply(first.meta)
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if posts.isEmpty {
                self.error = error
                phase = .failed
            } else {
                transientMessage = error.userMessage
            }
        } catch {}
    }

    func loadMoreIfNeeded(current post: PostSummary) async {
        guard post.postId == posts.last?.postId, hasNext, !isLoadingMore, phase == .loaded else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.page(request(page: page + 1))
            let known = Set(posts.map(\.postId))
            posts += next.items.filter { !known.contains($0.postId) }
            apply(next.meta)
        } catch {
            // 다시 내려오면 또 받아요
        }
    }

    private func apply(_ meta: PageMeta) {
        page = meta.page
        hasNext = meta.hasNext
        total = meta.totalElements
    }

    // MARK: - 상세에서 바뀐 것 반영

    /// 상세에서 좋아요 · 수정이 생겼어요. 좋아요 목록에서 좋아요를 풀었으면 빼요
    func replace(_ post: PostSummary) {
        if kind == .liked, !post.likedByMe {
            remove(postId: post.postId)
            return
        }
        guard let index = posts.firstIndex(where: { $0.postId == post.postId }) else { return }
        posts[index] = post
    }

    func remove(postId: Int64) {
        guard let index = posts.firstIndex(where: { $0.postId == postId }) else { return }
        posts.remove(at: index)
        total = max(0, total - 1)
    }

    /// 새로 올린 글을 맨 위에
    func prepend(_ post: PostSummary) {
        guard kind == .mine, !posts.contains(where: { $0.postId == post.postId }) else { return }
        posts.insert(post, at: 0)
        total += 1
    }

    // MARK: - 내 게시물: 고치기 · 지우기

    /// 고치기 전에 글 전체를 받아요 (목록 본문은 잘려 올 수 있어요)
    func detail(postId: Int64) async -> PostDetail? {
        do {
            return try await client.data(.post(id: postId))
        } catch let error as APIError {
            if error.code == .postNotFound {
                remove(postId: postId)
                transientMessage = "이미 지워진 게시물이에요"
            } else if error.kind != .cancelled {
                transientMessage = error.userMessage
            }
            return nil
        } catch {
            return nil
        }
    }

    func update(postId: Int64, content: String) async throws {
        let detail = try await client.data(.updatePost(id: postId, content: content))
        replace(detail.summary)
    }

    /// 성공하면 true
    func delete(postId: Int64) async -> Bool {
        do {
            try await client.execute(.deletePost(id: postId))
        } catch let error as APIError {
            guard error.code == .postNotFound else {
                if error.kind != .cancelled { transientMessage = error.userMessage }
                return false
            }
        } catch {
            return false
        }
        remove(postId: postId)
        return true
    }

    // MARK: - 좋아요한 게시물: 취소 · 되돌리기

    /// 바로 빼고 서버에 알려요. 실패하면 제자리에 돌려놔요. 되돌리기용으로 원래 자리를 돌려줘요
    @discardableResult
    func unlike(_ post: PostSummary) async -> Int? {
        guard let index = posts.firstIndex(where: { $0.postId == post.postId }) else { return nil }
        posts.remove(at: index)
        total = max(0, total - 1)
        do {
            _ = try await client.data(.unlikePost(id: post.postId))
        } catch let error as APIError {
            switch error.code {
            case .notLiked:
                break // 이미 풀려 있었어요
            case .postNotFound:
                transientMessage = "이미 지워진 게시물이에요"
            default:
                restore(post, at: index)
                if error.kind != .cancelled { transientMessage = error.userMessage }
                return nil
            }
        } catch {
            restore(post, at: index)
            return nil
        }
        return index
    }

    /// 토스트의 '되돌리기'
    func relike(_ post: PostSummary, at index: Int) async {
        restore(post, at: index)
        do {
            let result = try await client.data(.likePost(id: post.postId))
            if let i = posts.firstIndex(where: { $0.postId == post.postId }) {
                posts[i].likeCount = result.likeCount
                posts[i].likedByMe = true
            }
        } catch let error as APIError {
            if error.code == .alreadyLiked { return }
            remove(postId: post.postId)
            if error.kind != .cancelled {
                transientMessage = error.code == .postNotFound ? "이미 지워진 게시물이에요" : error.userMessage
            }
        } catch {
            remove(postId: post.postId)
        }
    }

    private func restore(_ post: PostSummary, at index: Int) {
        guard !posts.contains(where: { $0.postId == post.postId }) else { return }
        posts.insert(post, at: min(index, posts.count))
        total += 1
    }
}
