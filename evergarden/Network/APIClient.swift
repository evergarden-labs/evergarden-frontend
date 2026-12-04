//
//  APIClient.swift
//  evergarden
//
//  서버에 요청을 보내고 응답을 봉투 타입으로 바꿉니다.
//  실패하면 항상 `APIError`를 던집니다.
//
//  사용 예:
//    let trip = try await APIClient.shared.data(.trip(id: 12))           // data만
//    let page = try await APIClient.shared.page(.trips(page: 1))         // 번호 방식 목록
//    let feed = try await APIClient.shared.cursorPage(.feed(cursor: nil)) // 커서 방식 목록
//    try await APIClient.shared.execute(.deleteTrip(id: 12))             // 본문 없는 응답
//
//  인증 (AUTH-05, 디자인 '공통 오류' 인증 오류):
//  - `requiresAuth` 요청에는 `RequestAuthenticator`가 준 액세스 토큰을 붙입니다.
//  - 401 TOKEN_EXPIRED → 화면 없이 조용히 재발급하고 원래 요청을 한 번 더 보냅니다.
//  - 그 밖의 401(재발급도 실패, TOKEN_INVALID 등) → 세션 만료로 알리고 오류를 그대로 던집니다.
//  - 403 USER_BLOCKED · USER_WITHDRAWN → 계정 제한으로 알리고 오류를 그대로 던집니다.
//
import Foundation

/// 요청에 토큰을 붙이고, 만료되면 재발급하는 쪽 (구현: AuthSession)
nonisolated protocol RequestAuthenticator: Sendable {
    /// 지금 가진 액세스 토큰. 로그인 전이면 nil
    func accessToken() async -> String?
    /// `rejected` 토큰이 만료됐다고 거절당함 → 새 액세스 토큰을 받아 돌려줍니다.
    /// 여러 요청이 동시에 불러도 재발급은 한 번만 나가야 합니다.
    func refreshAccessToken(rejected: String?) async throws -> String
    /// 다시 로그인해야 하는 상태가 됨
    func sessionDidExpire() async
    /// 쓰는 도중 계정이 차단·탈퇴 상태가 됨 (403 USER_BLOCKED · USER_WITHDRAWN)
    func accountDidBecomeRestricted(_ error: ServerError) async
}

nonisolated final class APIClient: Sendable {
    /// 앱 전체에서 쓰는 클라이언트 (토큰 자동 첨부·재발급 포함)
    static let shared = APIClient(authenticator: AuthSession.shared)

    let config: APIConfig
    private let session: URLSession
    private let authenticator: (any RequestAuthenticator)?

    init(config: APIConfig = .current,
         session: URLSession? = nil,
         authenticator: (any RequestAuthenticator)? = nil) {
        self.config = config
        self.authenticator = authenticator
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = config.timeout
            configuration.waitsForConnectivity = false
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: - 보내기

    /// 봉투 전체(`data` + `meta`)를 돌려줍니다.
    func send<Payload, Meta>(_ request: APIRequest<Payload, Meta>) async throws -> APIEnvelope<Payload, Meta> {
        var urlRequest = try makeURLRequest(request)

        guard request.requiresAuth, let authenticator else {
            return try await sendOnce(urlRequest, as: APIEnvelope<Payload, Meta>.self)
        }

        let usedToken = await authenticator.accessToken()
        urlRequest.setBearer(usedToken)

        do {
            return try await sendOnce(urlRequest, as: APIEnvelope<Payload, Meta>.self)
        } catch let error as APIError {
            // 차단·탈퇴된 계정 → 계정 안내 화면으로 (디자인 '공통 오류': 차단·탈퇴는 계정 안내 화면)
            if case .server(403, let serverError) = error,
               serverError.code == .userBlocked || serverError.code == .userWithdrawn {
                await authenticator.accountDidBecomeRestricted(serverError)
                throw error
            }

            guard case .server(401, let serverError) = error else { throw error }

            // 만료가 아닌 401은 재발급해도 소용없음 → 다시 로그인
            guard serverError.code == .tokenExpired else {
                await authenticator.sessionDidExpire()
                throw error
            }

            // 조용히 재발급하고 한 번만 다시 보냄. 재발급 실패 시 AuthSession이 세션 만료를 알림
            let newToken = try await authenticator.refreshAccessToken(rejected: usedToken)
            urlRequest.setBearer(newToken)
            do {
                return try await sendOnce(urlRequest, as: APIEnvelope<Payload, Meta>.self)
            } catch let retryError as APIError {
                if case .server(401, _) = retryError { await authenticator.sessionDidExpire() }
                throw retryError
            }
        }
    }

    /// `data`만 돌려줍니다.
    func data<Payload, Meta>(_ request: APIRequest<Payload, Meta>) async throws -> Payload {
        try await send(request).data
    }

    /// 본문이 없는 요청 (`data: null`)
    func execute<Meta>(_ request: APIRequest<EmptyData?, Meta>) async throws {
        _ = try await send(request)
    }

    /// 번호 방식 목록
    func page<Item>(_ request: APIRequest<[Item], PageMeta>) async throws -> Page<Item> {
        let envelope = try await send(request)
        guard let meta = envelope.meta else { throw APIError.decoding("목록 응답에 meta(PageMeta)가 없어요: \(request.path)") }
        return Page(items: envelope.data, meta: meta)
    }

    /// 커서 방식 목록
    func cursorPage<Item>(_ request: APIRequest<[Item], CursorMeta>) async throws -> CursorPage<Item> {
        let envelope = try await send(request)
        guard let meta = envelope.meta else { throw APIError.decoding("목록 응답에 meta(CursorMeta)가 없어요: \(request.path)") }
        return CursorPage(items: envelope.data, meta: meta)
    }

    // MARK: - 내부

    private func makeURLRequest<Payload, Meta>(_ request: APIRequest<Payload, Meta>) throws -> URLRequest {
        var components = URLComponents(url: config.baseURL.appending(path: request.path), resolvingAgainstBaseURL: false)
        if !request.query.isEmpty {
            components?.queryItems = request.query
            // URLComponents는 '+'를 그대로 두는데, 서버는 '+'를 공백으로 읽으므로 직접 바꿈
            let encodedQuery = components?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
            components?.percentEncodedQuery = encodedQuery
        }
        guard let url = components?.url else {
            throw APIError.decoding("주소를 만들 수 없어요: \(request.path)")
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")

        if let body = request.body {
            do {
                urlRequest.httpBody = try APIDateCoding.makeEncoder().encode(body)
            } catch {
                throw APIError.decoding("요청 본문을 만들 수 없어요: \(error)")
            }
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return urlRequest
    }

    private func sendOnce<T: Decodable>(_ urlRequest: URLRequest, as type: T.Type) async throws -> T {
        let (body, response) = try await perform(urlRequest)
        return try decode(T.self, from: body, response: response)
    }

    /// 실제 전송. 서버에 닿지 못한 경우를 APIError로 바꿉니다.
    private func perform(_ urlRequest: URLRequest) async throws -> (Data, HTTPURLResponse) {
        #if DEBUG
        let started = Date()
        #endif
        do {
            let (body, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.invalidResponse(status: -1)
            }
            #if DEBUG
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            print("🌱 [API] \(urlRequest.httpMethod ?? "") \(urlRequest.url?.path() ?? "") → \(http.statusCode) (\(ms)ms)")
            #endif
            return (body, http)
        } catch let error as APIError {
            throw error
        } catch is CancellationError {
            throw APIError.cancelled
        } catch let error as URLError {
            #if DEBUG
            print("🥀 [API] \(urlRequest.httpMethod ?? "") \(urlRequest.url?.path() ?? "") → \(error.code.rawValue) \(error.localizedDescription)")
            #endif
            throw error.code == .cancelled ? APIError.cancelled : APIError.network(error)
        }
    }

    /// 상태 코드에 따라 성공 봉투 또는 오류 봉투로 해석합니다.
    private func decode<T: Decodable>(_ type: T.Type, from body: Data, response: HTTPURLResponse) throws -> T {
        let decoder = APIDateCoding.makeDecoder()

        guard (200..<300).contains(response.statusCode) else {
            if let envelope = try? decoder.decode(ServerErrorEnvelope.self, from: body) {
                throw APIError.server(status: response.statusCode, error: envelope.error)
            }
            throw APIError.invalidResponse(status: response.statusCode)
        }

        do {
            return try decoder.decode(T.self, from: body)
        } catch {
            #if DEBUG
            print("🥀 [API] 응답 해석 실패 \(response.url?.path() ?? ""): \(error)")
            #endif
            throw APIError.decoding(String(describing: error))
        }
    }
}

private nonisolated extension URLRequest {
    mutating func setBearer(_ token: String?) {
        setValue(token.map { "Bearer \($0)" }, forHTTPHeaderField: "Authorization")
    }
}
