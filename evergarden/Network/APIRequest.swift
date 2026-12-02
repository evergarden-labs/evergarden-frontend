//
//  APIRequest.swift
//  evergarden
//
//  요청 하나의 정의. "어디로, 무엇을 보내고, 무엇을 받는가"만 담고, 실제로 보내는 건 APIClient가 합니다.
//
//  사용 예 (도메인별 파일에서 응답 모양별로 묶어 정의해 두고 씁니다):
//    extension APIRequest where Payload == [TripSummary], Meta == PageMeta {
//        static func trips(page: Int) -> Self { .get("/trips", query: .page(page)) }
//    }
//    extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
//        static func deleteTrip(id: Int64) -> Self { .delete("/trips/\(id)") }
//    }
//
//    // 부르는 쪽
//    let page = try await APIClient.shared.page(.trips(page: 1))
//    try await APIClient.shared.execute(.deleteTrip(id: 12))
//
import Foundation

nonisolated enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

/// - `Payload`: 봉투의 `data` 모양. 본문이 없으면 `EmptyData?`
/// - `Meta`: 봉투의 `meta` 모양. 목록이 아니면 `EmptyMeta`
nonisolated struct APIRequest<Payload: Decodable & Sendable, Meta: Decodable & Sendable>: Sendable {
    let method: HTTPMethod
    /// baseURL 뒤에 붙는 경로. 예) "/trips/12/places"
    let path: String
    var query: [URLQueryItem] = []
    /// JSON으로 보낼 본문
    var body: (any Encodable & Sendable)? = nil
    /// false면 Authorization 헤더를 붙이지 않음 (로그인, 토큰 재발급 등 `security: []` 오퍼레이션)
    var requiresAuth: Bool = true
}

// MARK: - 만들기 도우미

nonisolated extension APIRequest {
    static func get(_ path: String, query: [URLQueryItem] = [], requiresAuth: Bool = true) -> Self {
        Self(method: .get, path: path, query: query, requiresAuth: requiresAuth)
    }

    static func post(_ path: String, body: (any Encodable & Sendable)? = nil, query: [URLQueryItem] = [], requiresAuth: Bool = true) -> Self {
        Self(method: .post, path: path, query: query, body: body, requiresAuth: requiresAuth)
    }

    static func put(_ path: String, body: (any Encodable & Sendable)? = nil, requiresAuth: Bool = true) -> Self {
        Self(method: .put, path: path, body: body, requiresAuth: requiresAuth)
    }

    static func patch(_ path: String, body: (any Encodable & Sendable)? = nil, requiresAuth: Bool = true) -> Self {
        Self(method: .patch, path: path, body: body, requiresAuth: requiresAuth)
    }

    static func delete(_ path: String, body: (any Encodable & Sendable)? = nil, requiresAuth: Bool = true) -> Self {
        Self(method: .delete, path: path, body: body, requiresAuth: requiresAuth)
    }
}

// MARK: - 쿼리 도우미

nonisolated extension Array where Element == URLQueryItem {
    /// 번호 방식 목록 (`page`는 1부터)
    static func page(_ page: Int, size: Int = PageSize.default) -> [URLQueryItem] {
        [URLQueryItem(name: "page", value: String(page)),
         URLQueryItem(name: "size", value: String(Swift.min(size, PageSize.max)))]
    }

    /// 커서 방식 목록 (첫 페이지는 cursor 없이)
    static func cursor(_ cursor: String?, size: Int = PageSize.default) -> [URLQueryItem] {
        var items = [URLQueryItem(name: "size", value: String(Swift.min(size, PageSize.max)))]
        if let cursor { items.append(URLQueryItem(name: "cursor", value: cursor)) }
        return items
    }

    /// 값이 nil이면 빼고 넣습니다. 예) `.optional([("keyword", keyword), ("regionCode", code)])`
    static func optional(_ pairs: [(String, String?)]) -> [URLQueryItem] {
        pairs.compactMap { name, value in value.map { URLQueryItem(name: name, value: $0) } }
    }
}
