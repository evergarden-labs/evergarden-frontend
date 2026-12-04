//
//  CommunityModels.swift
//  evergarden
//
//  커뮤니티 모델 · 요청 — evergardenapi.yaml '커뮤니티' 태그
//  필드 이름은 백엔드 DTO(community/dto)와 같습니다.
//
import Foundation

// MARK: - 모델

/// 글쓴이 (게시물 · 댓글 공통)
nonisolated struct PostAuthor: Decodable, Hashable, Sendable {
    let userId: Int64
    let nickname: String
    let profileImageUrl: URL?
}

/// 피드 한 칸 (COMM-01 · COMM-02)
nonisolated struct PostSummary: Decodable, Hashable, Sendable, Identifiable {
    let postId: Int64
    let author: PostAuthor
    /// 피드에서는 앞부분만 잘려 올 수 있어요
    let content: String
    /// 공유한 아카이브의 대표 사진, 없으면 코스 첫 장소의 사진
    let thumbnailUrl: URL?
    var likeCount: Int
    /// 대댓글 포함
    let commentCount: Int
    var likedByMe: Bool
    /// 올릴 때 굳힌 지역 (ADR-003)
    let regions: [RegionSummary]
    let createdAt: Date

    var id: Int64 { postId }
}

/// 피드 정렬. 인기는 최근 30일 안의 글만 좋아요 순 (ADR-019 · ADR-044)
nonisolated enum PostSort: String, CaseIterable, Sendable {
    case popular = "POPULAR"
    case latest = "LATEST"

    var label: String {
        switch self {
        case .popular: "인기 · 최근 30일"
        case .latest: "최신"
        }
    }
}

// MARK: - 요청

nonisolated extension APIRequest where Payload == [PostSummary], Meta == CursorMeta {
    /// 전체 피드 (COMM-01)
    static func posts(sort: PostSort, cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/posts", query: [URLQueryItem(name: "sort", value: sort.rawValue)] + .cursor(cursor, size: size))
    }

    /// 지역별 피드 (COMM-02). 코스에 들어 있었거나 직접 고른 지역이면 다 나와요. 404 REGION_NOT_FOUND
    static func regionPosts(_ regionCode: String, sort: PostSort, cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/regions/\(regionCode)/posts",
             query: [URLQueryItem(name: "sort", value: sort.rawValue)] + .cursor(cursor, size: size))
    }
}
