//
//  APIError.swift
//  evergarden
//
//  API 요청이 실패했을 때 던지는 오류.
//
//  서버 오류 봉투 (docs/error-codes.md §1):
//    { "error": { "code": "TRIP_NOT_FOUND", "message": "여행 일정을 찾을 수 없습니다.", "details": null } }
//  - `message`는 사용자에게 그대로 보여줘도 되는 한국어 문장입니다.
//  - `413` · `415`는 쓰지 않고 `400`으로 옵니다. 원인은 `code`로 구분합니다 (ADR-014).
//
import Foundation

/// 서버가 보낸 오류 본문 (`error` 안쪽)
nonisolated struct ServerError: Decodable, Equatable, Sendable {
    let code: APIErrorCode
    let message: String
    let details: JSONValue?

    /// 검증 실패(`INVALID_REQUEST`)의 필드별 사유
    struct FieldError: Decodable, Equatable, Sendable {
        let field: String
        let reason: String
    }

    /// `details.fields[]` — 형태가 고정된 유일한 details
    var fieldErrors: [FieldError] {
        guard case .object(let object)? = details, let fields = object["fields"] else { return [] }
        return (try? fields.decode([FieldError].self)) ?? []
    }

    /// 코드별 details를 원하는 모양으로 꺼냅니다.
    /// 예) `TRIP_DAYS_HAVE_PLACES` → `details.displacedDays`, `USER_BLOCKED` → `details.reason`
    func details<T: Decodable>(as type: T.Type, using decoder: JSONDecoder = JSONDecoder()) -> T? {
        guard let details, details != .null else { return nil }
        return try? details.decode(T.self, using: decoder)
    }
}

/// 오류 봉투 전체 `{ "error": ... }`
nonisolated struct ServerErrorEnvelope: Decodable, Sendable {
    let error: ServerError
}

nonisolated enum APIError: Error, Sendable {
    /// 서버가 오류 봉투로 답함 (400 · 401 · 403 · 404 · 409 · 500 · 503)
    case server(status: Int, error: ServerError)
    /// 서버에 닿지 못함 — 오프라인, 시간 초과, 연결 실패 (COMMON-07, 앱에서 판단)
    case network(URLError)
    /// 요청을 취소함 (화면을 떠나서 작업이 취소된 경우). 사용자에게 알리지 않습니다
    case cancelled
    /// 성공 응답이었지만 모양이 예상과 달라 해석하지 못함
    case decoding(String)
    /// 봉투 형식이 아닌 응답 (게이트웨이 HTML 오류 등)
    case invalidResponse(status: Int)
}

// MARK: - 화면에서 쓰기 편하게

nonisolated extension APIError {
    /// 화면을 어떻게 바꿀지 고르는 분류 (디자인 '공통 오류 · 빈 화면')
    enum Kind: Equatable, Sendable {
        /// 인터넷 연결 끊김 → 전체 화면 '다시 시도', 작성 중인 글은 지우지 않음
        case network
        /// 401 → TOKEN_EXPIRED는 조용히 재발급, 그 외는 '세션 만료' 안내
        case unauthorized
        /// 403 → '볼 수 없는 페이지예요'. 차단·탈퇴는 계정 안내 화면
        case forbidden
        /// 404 → '찾을 수 없어요'
        case notFound
        /// 400 → 입력칸 아래 빨간 문구 (화면 전체를 바꾸지 않음)
        case invalidInput
        /// 409 → 짧게 토스트, 화면은 최신 상태로
        case conflict
        /// 503 TOUR_API_UNAVAILABLE → '관광 정보를 잠깐 못 불러와요'
        case externalUnavailable
        /// 500, 해석 실패 등 → '잠시 문제가 생겼어요'
        case server
        /// 취소 — 아무것도 보여주지 않음
        case cancelled
    }

    var kind: Kind {
        switch self {
        case .network: return .network
        case .cancelled: return .cancelled
        case .decoding, .invalidResponse: return .server
        case .server(let status, let error):
            switch status {
            case 400: return .invalidInput
            case 401: return .unauthorized
            case 403: return .forbidden
            case 404: return .notFound
            case 409: return .conflict
            case 503: return error.code == .tourAPIUnavailable ? .externalUnavailable : .server
            default: return .server
            }
        }
    }

    /// 서버 오류 코드. 서버에 닿지 못했거나 봉투가 아니면 nil
    var code: APIErrorCode? {
        if case .server(_, let error) = self { return error.code }
        return nil
    }

    /// 서버 오류 본문. 없으면 nil
    var serverError: ServerError? {
        if case .server(_, let error) = self { return error }
        return nil
    }

    /// 입력칸별 오류 문구 `[필드 이름: 사유]` — `EGTextField(message: .error(...))`에 넣습니다
    var fieldErrors: [String: String] {
        guard let serverError else { return [:] }
        return Dictionary(serverError.fieldErrors.map { ($0.field, $0.reason) },
                          uniquingKeysWith: { first, _ in first })
    }

    /// 사용자에게 보여줄 문장. 서버 문장이 있으면 그대로, 없으면 디자인의 공통 문구
    var userMessage: String {
        switch self {
        case .server(_, let error):
            return error.message
        case .network:
            return "인터넷 연결이 끊겼어요. 와이파이나 데이터를 확인하고 다시 시도해 주세요."
        case .cancelled:
            return ""
        case .decoding, .invalidResponse:
            return "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
        }
    }
}

nonisolated extension APIError: LocalizedError {
    var errorDescription: String? { userMessage }
}

nonisolated extension APIError: CustomDebugStringConvertible {
    var debugDescription: String {
        switch self {
        case .server(let status, let error): return "APIError.server(\(status), \(error.code): \(error.message))"
        case .network(let error): return "APIError.network(\(error.code.rawValue): \(error.localizedDescription))"
        case .cancelled: return "APIError.cancelled"
        case .decoding(let detail): return "APIError.decoding(\(detail))"
        case .invalidResponse(let status): return "APIError.invalidResponse(\(status))"
        }
    }
}
