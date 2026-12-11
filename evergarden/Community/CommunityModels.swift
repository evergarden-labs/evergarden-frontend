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

/// 올릴 때 무엇을 공유했는지. 원본이 지워진 뒤에도 남아요 (ADR-002)
nonisolated enum ShareType: String, Decodable, Hashable, Sendable {
    case course = "COURSE"
    case archive = "ARCHIVE"
    case both = "BOTH"

    var includesCourse: Bool { self != .archive }
    var includesArchive: Bool { self != .course }
}

/// 원본이 지워진 공유 (COMM-17)
nonisolated enum DeletedShare: String, Decodable, Hashable, Sendable {
    case course = "COURSE"
    case archive = "ARCHIVE"
}

/// 상세에 담긴 공유 코스 — TripSummary 중 화면에 쓰는 것만
nonisolated struct SharedCourseSummary: Decodable, Hashable, Sendable {
    let tripId: Int64
    let title: String
    let startDate: DateOnly
    let endDate: DateOnly
    let regions: [RegionSummary]
    let placeCount: Int
    let thumbnailUrl: URL?
}

/// 상세에 담긴 공유 아카이브 — ArchiveSummary 중 화면에 쓰는 것만
/// (보는 사람이 참여자가 아니면 myRole이 비어 올 수 있어 ArchiveSummary를 그대로 쓰지 않아요)
nonisolated struct SharedArchiveSummary: Decodable, Hashable, Sendable {
    let archiveId: Int64
    let title: String
    let theme: ArchiveTheme
    let coverImageUrl: URL?
    let itemCount: Int
}

/// 게시물 상세 (COMM-03 · COMM-17). 댓글은 따로 받아요
nonisolated struct PostDetail: Decodable, Hashable, Sendable, Identifiable {
    let postId: Int64
    let author: PostAuthor
    let content: String
    let thumbnailUrl: URL?
    var likeCount: Int
    /// 대댓글 포함. 댓글을 달거나 답글을 지우면 화면에서 바로 고쳐요
    var commentCount: Int
    var likedByMe: Bool
    let regions: [RegionSummary]
    let createdAt: Date
    let shareType: ShareType
    /// 지워졌으면 nil
    let sharedCourse: SharedCourseSummary?
    let sharedArchive: SharedArchiveSummary?
    let deletedShare: [DeletedShare]?
    /// 좋아요 수가 바뀌어도 함께 바뀌어서 '수정됨' 표시에는 못 써요
    let updatedAt: Date?
    /// 글에 직접 붙인 사진 (ADR-080). 붙인 순서대로, 촬영 위치는 빠져서 와요. 예전 서버는 안 보내요
    let media: [Media]?

    var id: Int64 { postId }

    var isCourseDeleted: Bool {
        shareType.includesCourse && (sharedCourse == nil || deletedShare?.contains(.course) == true)
    }

    var isArchiveDeleted: Bool {
        shareType.includesArchive && (sharedArchive == nil || deletedShare?.contains(.archive) == true)
    }

    /// 피드 카드에 되돌려 쓸 모양 (본문은 상세의 전체 글)
    var summary: PostSummary {
        PostSummary(postId: postId, author: author, content: content, thumbnailUrl: thumbnailUrl,
                    likeCount: likeCount, commentCount: commentCount, likedByMe: likedByMe,
                    regions: regions, createdAt: createdAt)
    }
}

/// 좋아요 · 취소 결과 (COMM-07 · COMM-19)
nonisolated struct LikeResult: Decodable, Hashable, Sendable {
    let postId: Int64
    let likeCount: Int
    let likedByMe: Bool
}

/// 게시물 올리기 (COMM-04). tripId · archiveId 중 하나는 있어야 하고, 코스가 없으면 regionCodes 필수
/// 공유 코스 가져오기 (PLAN-12). 시작일은 꼭 있어야 하고, 제목을 비우면 원본 제목을 써요
nonisolated struct CourseImportBody: Encodable, Sendable {
    let startDate: DateOnly
    let title: String?
}

/// 공유 아카이브 틀 가져오기 (ARCH-16). 내 아카이브 이름 (1~60자)
nonisolated struct ArchiveImportBody: Encodable, Sendable {
    let title: String
}

nonisolated struct PostCreateBody: Encodable, Sendable {
    let content: String
    let tripId: Int64?
    let archiveId: Int64?
    /// 코스를 공유하면 서버가 일정에서 뽑아요 — 그땐 nil
    let regionCodes: [String]?
    /// 붙인 사진 (최대 10장, 사진만). 없으면 nil
    let mediaIds: [Int64]?
}

nonisolated struct PostUpdateBody: Encodable, Sendable {
    let content: String
}

/// 댓글 · 대댓글 상태
nonisolated enum CommentStatus: String, Decodable, Hashable, Sendable {
    case active = "ACTIVE"
    case deleted = "DELETED"
}

/// 대댓글 (COMM-14). 지운 대댓글은 목록에서 아예 빠져요
nonisolated struct PostReply: Decodable, Hashable, Sendable, Identifiable {
    let replyId: Int64
    let parentCommentId: Int64
    let author: PostAuthor
    /// 지웠으면 nil
    var content: String?
    var status: CommentStatus
    let createdAt: Date
    var updatedAt: Date?

    var id: Int64 { replyId }
    /// 본문을 고친 적 있는지 (답글이 달려도 댓글의 updatedAt은 안 바뀌어요)
    var isEdited: Bool { updatedAt.map { $0.timeIntervalSince(createdAt) > 1 } ?? false }
}

/// 댓글 (COMM-11). 지운 댓글도 자리는 남고 content가 nil이에요 (ADR-007)
nonisolated struct PostComment: Decodable, Hashable, Sendable, Identifiable {
    let commentId: Int64
    let author: PostAuthor
    var content: String?
    var status: CommentStatus
    /// 살아 있는 대댓글 수
    var replyCount: Int
    /// 앞의 몇 개(3개)만 미리 와요. 나머지는 '답글 더 보기'로
    var replies: [PostReply]
    let createdAt: Date
    var updatedAt: Date?

    var id: Int64 { commentId }
    var isDeleted: Bool { status == .deleted || content == nil }
    var isEdited: Bool { updatedAt.map { $0.timeIntervalSince(createdAt) > 1 } ?? false }

    enum CodingKeys: String, CodingKey {
        case commentId, author, content, status, replyCount, replies, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commentId = try c.decode(Int64.self, forKey: .commentId)
        author = try c.decode(PostAuthor.self, forKey: .author)
        content = try c.decodeIfPresent(String.self, forKey: .content)
        status = try c.decode(CommentStatus.self, forKey: .status)
        replyCount = try c.decode(Int.self, forKey: .replyCount)
        replies = try c.decodeIfPresent([PostReply].self, forKey: .replies) ?? []
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}

nonisolated struct CommentWriteBody: Encodable, Sendable {
    let content: String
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

nonisolated extension APIRequest where Payload == PostDetail, Meta == EmptyMeta {
    /// 상세 (COMM-03). 공유 원본만 지워졌으면 200 + deletedShare. 404 POST_NOT_FOUND
    static func post(id: Int64) -> Self {
        .get("/posts/\(id)")
    }

    /// 올리기 (COMM-04). 400 INVALID_SHARE_TARGET · REGION_REQUIRED, 403 NOT_RESOURCE_OWNER(남의 것),
    /// 404 TRIP_NOT_FOUND · ARCHIVE_NOT_FOUND · REGION_NOT_FOUND
    static func createPost(_ body: PostCreateBody) -> Self {
        .post("/posts", body: body)
    }

    /// 본문만 고쳐요. 공유 대상 · 지역은 못 바꿔요 (ADR-045). 403 NOT_RESOURCE_OWNER
    static func updatePost(id: Int64, content: String) -> Self {
        .patch("/posts/\(id)", body: PostUpdateBody(content: content))
    }
}

nonisolated extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
    /// 삭제 (COMM-06). 공유했던 코스 · 아카이브는 남아요. 403 NOT_RESOURCE_OWNER
    static func deletePost(id: Int64) -> Self {
        .delete("/posts/\(id)")
    }
}

nonisolated extension APIRequest where Payload == LikeResult, Meta == EmptyMeta {
    /// 좋아요 (COMM-07). 409 ALREADY_LIKED
    static func likePost(id: Int64) -> Self {
        .post("/posts/\(id)/like")
    }

    /// 좋아요 취소 (COMM-19). 409 NOT_LIKED
    static func unlikePost(id: Int64) -> Self {
        .delete("/posts/\(id)/like")
    }
}

// MARK: - 댓글 요청

nonisolated extension APIRequest where Payload == [PostComment], Meta == CursorMeta {
    /// 댓글 목록 (COMM-03) — 작성 순. 지운 댓글도 자리를 지켜요
    static func comments(postId: Int64, cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/posts/\(postId)/comments", query: .cursor(cursor, size: size))
    }
}

nonisolated extension APIRequest where Payload == PostComment, Meta == EmptyMeta {
    /// 댓글 달기 (COMM-11). 404 POST_NOT_FOUND
    static func createComment(postId: Int64, content: String) -> Self {
        .post("/posts/\(postId)/comments", body: CommentWriteBody(content: content))
    }

    /// 댓글 고치기 (COMM-12). 403 NOT_RESOURCE_OWNER · 404 COMMENT_NOT_FOUND
    static func updateComment(id: Int64, content: String) -> Self {
        .patch("/comments/\(id)", body: CommentWriteBody(content: content))
    }
}

nonisolated extension APIRequest where Payload == [PostReply], Meta == CursorMeta {
    /// 대댓글 목록 (COMM-03) — 작성 순
    static func replies(commentId: Int64, cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/comments/\(commentId)/replies", query: .cursor(cursor, size: size))
    }
}

nonisolated extension APIRequest where Payload == PostReply, Meta == EmptyMeta {
    /// 답글 달기 (COMM-14). 깊이는 1단계까지
    static func createReply(commentId: Int64, content: String) -> Self {
        .post("/comments/\(commentId)/replies", body: CommentWriteBody(content: content))
    }

    /// 답글 고치기 (COMM-15)
    static func updateReply(id: Int64, content: String) -> Self {
        .patch("/replies/\(id)", body: CommentWriteBody(content: content))
    }
}

nonisolated extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
    /// 댓글 지우기 (COMM-13). 자리는 남고 '삭제된 댓글'로 보여요
    static func deleteComment(id: Int64) -> Self {
        .delete("/comments/\(id)")
    }

    /// 답글 지우기 (COMM-16). 목록에서 빠져요
    static func deleteReply(id: Int64) -> Self {
        .delete("/replies/\(id)")
    }
}

// MARK: - 공유한 코스 · 아카이브 가져오기

nonisolated extension APIRequest where Payload == TripDetail, Meta == EmptyMeta {
    /// 공유 코스를 내 일정으로 복사 (PLAN-12). 장소 · 순서 · 메모까지, 일차는 시작일부터 다시 매겨요
    /// 404 POST_NOT_FOUND · TRIP_NOT_FOUND(원본이 지워짐)
    static func importCourse(postId: Int64, _ body: CourseImportBody) -> Self {
        .post("/posts/\(postId)/course/import", body: body)
    }
}

nonisolated extension APIRequest where Payload == ArchiveDetail, Meta == EmptyMeta {
    /// 공유 아카이브의 틀(테마 · 배치 · 스티커)로 내 아카이브 만들기 (ARCH-16). 사진 · 영상은 빼요
    /// 404 POST_NOT_FOUND · ARCHIVE_NOT_FOUND(원본이 지워짐)
    static func importArchive(postId: Int64, _ body: ArchiveImportBody) -> Self {
        .post("/posts/\(postId)/archive/import", body: body)
    }
}

// MARK: - 공유한 코스 · 아카이브 미리보기 (COMM-03)

/// 게시물에 공유된 아카이브를 남이 보는 모양 — 보는 사람 역할 · 참여자는 없고, 사진의 촬영 위치는 서버가 빼서 줘요
nonisolated struct SharedArchivePreview: Decodable, Hashable, Sendable {
    let archiveId: Int64
    let title: String
    let theme: ArchiveTheme
    let designKey: String
    let coverImageUrl: URL?
    let startDate: DateOnly?
    let endDate: DateOnly?
    let itemCount: Int
    /// sortOrder 오름차순
    let items: [ArchiveItem]
    /// zOrder 오름차순
    let decorations: [ArchiveDecoration]
}

nonisolated extension APIRequest where Payload == TripDetail, Meta == EmptyMeta {
    /// 공유된 코스 미리보기 — 일정 소유자가 아니어도 게시물을 거치면 볼 수 있어요
    /// 404 POST_NOT_FOUND · TRIP_NOT_FOUND(원본이 지워짐)
    static func sharedCourse(postId: Int64) -> Self {
        .get("/posts/\(postId)/course")
    }
}

nonisolated extension APIRequest where Payload == SharedArchivePreview, Meta == EmptyMeta {
    /// 공유된 아카이브 미리보기 — 참여자가 아니어도 게시물을 거치면 볼 수 있어요
    /// 404 POST_NOT_FOUND · ARCHIVE_NOT_FOUND(원본이 지워짐)
    static func sharedArchive(postId: Int64) -> Self {
        .get("/posts/\(postId)/archive")
    }
}

// MARK: - 신고 (COMM-10 · COMM-18)

/// 신고 사유 (ADR-046). 기타는 설명이 꼭 있어야 해요
nonisolated enum ReportReason: String, Codable, CaseIterable, Identifiable, Sendable {
    case obscene = "OBSCENE"
    case abuse = "ABUSE"
    case spam = "SPAM"
    case falseInfo = "FALSE_INFO"
    case etc = "ETC"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .obscene: "음란하거나 선정적이에요"
        case .abuse: "욕설·비방이 있어요"
        case .spam: "스팸·광고예요"
        case .falseInfo: "거짓 정보예요"
        case .etc: "기타"
        }
    }
}

nonisolated struct ReportBody: Encodable, Sendable {
    let reason: ReportReason
    /// 기타면 필수, 200자까지
    let detail: String?
}

/// 접수 결과 — 바로 조치되지 않고 운영자가 검토해요
nonisolated struct ReportResult: Decodable, Sendable {
    let reportId: Int64
    let status: String
}

nonisolated extension APIRequest where Payload == ReportResult, Meta == EmptyMeta {
    /// 게시물 신고. 404 POST_NOT_FOUND · 409 ALREADY_REPORTED
    static func reportPost(id: Int64, _ body: ReportBody) -> Self {
        .post("/posts/\(id)/reports", body: body)
    }

    /// 댓글 신고. 404 COMMENT_NOT_FOUND · 409 ALREADY_REPORTED
    static func reportComment(id: Int64, _ body: ReportBody) -> Self {
        .post("/comments/\(id)/reports", body: body)
    }

    /// 답글 신고. 404 COMMENT_NOT_FOUND · 409 ALREADY_REPORTED
    static func reportReply(id: Int64, _ body: ReportBody) -> Self {
        .post("/replies/\(id)/reports", body: body)
    }
}

// MARK: - 작성자 프로필 (COMM-20)

nonisolated extension APIRequest where Payload == PublicProfile, Meta == EmptyMeta {
    /// 닉네임 · 사진 · 공개 게시물 수. 탈퇴 · 차단 회원은 404 USER_NOT_FOUND
    static func userProfile(id: Int64) -> Self {
        .get("/users/\(id)")
    }
}

nonisolated extension APIRequest where Payload == [PostSummary], Meta == PageMeta {
    /// 그 사람이 올린 게시물, 최신순
    static func userPosts(id: Int64, page: Int, size: Int = PageSize.default) -> Self {
        .get("/users/\(id)/posts", query: .page(page, size: size))
    }
}

// MARK: - 마이페이지 · 내 게시물 · 좋아요한 게시물 (COMM-09 · COMM-08)

nonisolated extension APIRequest where Payload == [PostSummary], Meta == PageMeta {
    /// 내가 올린 게시물, 최신순 (지운 글은 빠져요)
    static func myPosts(page: Int, size: Int = PageSize.default) -> Self {
        .get("/users/me/posts", query: .page(page, size: size))
    }

    /// 내가 좋아요한 게시물, 최근에 누른 순 (지워진 글은 빠져요)
    static func myLikedPosts(page: Int, size: Int = PageSize.default) -> Self {
        .get("/users/me/likes", query: .page(page, size: size))
    }
}
