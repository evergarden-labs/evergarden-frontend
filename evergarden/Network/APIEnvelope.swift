//
//  APIEnvelope.swift
//  evergarden
//
//  서버 응답 봉투 (evergardenapi.yaml §1, ADR-008 · ADR-009)
//
//  성공: { "data": ..., "meta": ... }   — 본문이 없어도 204 대신 200 + data: null
//  실패: { "error": { "code", "message", "details" } }   → APIError.swift
//
//  목록은 `data`가 배열이고 `meta`에 페이지 정보가 옵니다.
//    { "data": [ {...}, {...} ], "meta": { "page": 1, "size": 20, ... } }
//
import Foundation

/// 성공 응답 봉투. `meta`가 없는 응답은 `Meta`에 `EmptyMeta`를 씁니다.
nonisolated struct APIEnvelope<Payload: Decodable, Meta: Decodable>: Decodable {
    let data: Payload
    let meta: Meta?
}

/// `data: null`로 오는 응답 (삭제, 읽음 처리 등)
nonisolated struct EmptyData: Decodable, Equatable, Sendable {
    init() {}
    init(from decoder: Decoder) throws {}
}

/// `meta: null`인 응답
nonisolated struct EmptyMeta: Decodable, Equatable, Sendable {
    init() {}
    init(from decoder: Decoder) throws {}
}

// MARK: - 목록 나누기 (evergardenapi.yaml §4, ADR-011 · ADR-058)

/// 번호 방식 — 일정 목록, 좋아요 목록, 알림 목록. `page`는 1부터 시작
nonisolated struct PageMeta: Decodable, Equatable, Sendable {
    let page: Int
    let size: Int
    let totalElements: Int
    let totalPages: Int

    var hasNext: Bool { page < totalPages }
}

/// 커서 방식 — 아카이브 목록, 타임캡슐 목록, 커뮤니티 피드 (무한 스크롤)
/// `nextCursor`는 해석하지 않고 다음 요청의 `cursor`에 그대로 넣습니다.
nonisolated struct CursorMeta: Decodable, Equatable, Sendable {
    let nextCursor: String?
    let hasNext: Bool
}

/// 번호 방식 목록 한 페이지 (봉투의 `data` 배열 + `meta`)
nonisolated struct Page<Item> {
    let items: [Item]
    let meta: PageMeta
}

/// 커서 방식 목록 한 묶음 (봉투의 `data` 배열 + `meta`)
nonisolated struct CursorPage<Item> {
    let items: [Item]
    let meta: CursorMeta
}

nonisolated extension Page: Sendable where Item: Sendable {}
nonisolated extension CursorPage: Sendable where Item: Sendable {}

nonisolated enum PageSize {
    /// 서버 기본값
    static let `default` = 20
    /// 서버 최댓값
    static let max = 50
}
