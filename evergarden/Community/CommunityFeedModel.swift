//
//  CommunityFeedModel.swift
//  evergarden
//
//  커뮤니티 피드 상태 (COMM-01 · COMM-02). 커서 방식이라 아래로 내리면 다음 묶음을 이어 붙여요.
//  - 정렬(인기 · 최신)이나 지역을 바꾸면 처음부터 다시 받아요. 늦게 온 예전 응답은 버려요
//  - 처음 불러오기 실패 → 화면 전체를 오류 화면으로
//  - 이미 목록이 있는데 새로고침 · 다음 묶음 실패 → 목록은 두고 토스트로만
//  - 지역 칩: '전체' + 내가 골라 본 지역 (기기에 기억, 최근 것이 앞, 최대 6개)
//
import Foundation
import Observation

@Observable
final class CommunityFeedModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var posts: [PostSummary] = []
    private(set) var isLoadingMore = false
    private(set) var error: APIError?
    var transientMessage: String?

    private(set) var sort: PostSort = .popular
    /// nil이면 전체
    private(set) var region: RegionSummary?
    /// 지역 칩 (전체 다음에 나와요)
    private(set) var savedRegions: [RegionSummary]

    @ObservationIgnored private var cursor: String?
    @ObservationIgnored private var hasNext = true
    /// 정렬 · 지역이 바뀔 때마다 올라가요. 응답이 왔을 때 다르면 버려요
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let defaults: UserDefaults

    static let maxSavedRegions = 6
    private static let regionsKey = "community.savedRegions"

    init(client: APIClient = .shared, defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        savedRegions = Self.loadRegions(from: defaults)
    }

    // MARK: - 불러오기

    func loadIfNeeded() async {
        guard posts.isEmpty, phase != .loaded else { return }
        await reload()
    }

    /// 처음 · 당겨서 새로고침 · 다시 시도 · 정렬/지역 바꿈
    func reload() async {
        generation += 1
        let current = generation
        if posts.isEmpty { phase = .loading }
        do {
            let first = try await client.cursorPage(request(cursor: nil))
            guard current == generation else { return }
            posts = first.items
            cursor = first.meta.nextCursor
            hasNext = first.meta.hasNext && first.meta.nextCursor != nil
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard current == generation, apiError.kind != .cancelled else { return }
            if posts.isEmpty {
                error = apiError
                phase = .failed
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
    }

    /// 목록 끝에 닿으면 다음 묶음
    func loadMoreIfNeeded(current post: PostSummary) async {
        guard hasNext, !isLoadingMore, phase == .loaded, post.id == posts.last?.id else { return }
        let current = generation
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let next = try await client.cursorPage(request(cursor: cursor))
            guard current == generation else { return }
            // 그사이 순서가 바뀌어 겹친 글은 빼고 붙여요 (인기순은 좋아요가 늘면 자리가 바뀌어요)
            let known = Set(posts.map(\.id))
            posts += next.items.filter { !known.contains($0.id) }
            cursor = next.meta.nextCursor
            hasNext = next.meta.hasNext && next.meta.nextCursor != nil
        } catch let apiError as APIError {
            guard current == generation, apiError.kind != .cancelled else { return }
            transientMessage = apiError.userMessage
        } catch {}
    }

    private func request(cursor: String?) -> APIRequest<[PostSummary], CursorMeta> {
        if let region {
            .regionPosts(region.code, sort: sort, cursor: cursor)
        } else {
            .posts(sort: sort, cursor: cursor)
        }
    }

    // MARK: - 상세에서 바뀐 것 반영

    /// 좋아요 · 수정 결과로 카드를 바꿔 끼워요 (목록에 없으면 그대로)
    func apply(_ post: PostSummary) {
        guard let index = posts.firstIndex(where: { $0.id == post.id }), posts[index] != post else { return }
        posts[index] = post
    }

    /// 방금 올린 글을 맨 위에 (보고 있는 지역과 상관없는 글이면 붙이지 않아요)
    func prepend(_ post: PostSummary) {
        guard !posts.contains(where: { $0.id == post.id }) else { return }
        if let region {
            // 시/도를 보고 있으면 그 아래 시군구 글도 나와요 (시군구 코드는 시/도 코드로 시작)
            guard post.regions.contains(where: { $0.code == region.code || $0.code.hasPrefix(region.code) }) else { return }
        }
        posts.insert(post, at: 0)
        if phase != .loaded { phase = .loaded }
    }

    /// 지운 글은 목록에서 빼요
    func remove(postId: Int64) {
        posts.removeAll { $0.id == postId }
    }

    // MARK: - 정렬 · 지역

    func select(sort newSort: PostSort) async {
        guard newSort != sort else { return }
        sort = newSort
        await restart()
    }

    /// nil이면 전체
    func select(region newRegion: RegionSummary?) async {
        guard newRegion?.code != region?.code else { return }
        region = newRegion
        if let newRegion { remember(newRegion) }
        await restart()
    }

    /// 지역 칩에서 빼기. 보고 있던 지역이면 전체로
    func forget(_ target: RegionSummary) async {
        savedRegions.removeAll { $0.code == target.code }
        saveRegions()
        if region?.code == target.code {
            region = nil
            await restart()
        }
    }

    /// 다른 조건의 목록이 잠깐이라도 섞여 보이지 않게 비우고 처음부터
    private func restart() async {
        posts = []
        cursor = nil
        hasNext = true
        await reload()
    }

    private func remember(_ region: RegionSummary) {
        guard !savedRegions.contains(where: { $0.code == region.code }) else { return }
        savedRegions.insert(region, at: 0)
        savedRegions = Array(savedRegions.prefix(Self.maxSavedRegions))
        saveRegions()
    }

    private func saveRegions() {
        if let data = try? JSONEncoder().encode(savedRegions) {
            defaults.set(data, forKey: Self.regionsKey)
        }
    }

    private static func loadRegions(from defaults: UserDefaults) -> [RegionSummary] {
        guard let data = defaults.data(forKey: regionsKey),
              let regions = try? JSONDecoder().decode([RegionSummary].self, from: data) else { return [] }
        return regions
    }
}
