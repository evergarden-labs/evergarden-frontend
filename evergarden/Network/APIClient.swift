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
//  토큰(Authorization 헤더)은 `AccessTokenProvider`가 넣어 줍니다.
//  401 TOKEN_EXPIRED일 때 재발급 후 다시 보내는 처리는 토큰 관리 단계에서 붙입니다.
//
import Foundation

/// 요청에 붙일 액세스 토큰을 알려주는 쪽 (토큰 관리 단계에서 구현)
nonisolated protocol AccessTokenProvider: Sendable {
    func accessToken() async -> String?
}

nonisolated final class APIClient: Sendable {
    static let shared = APIClient()

    let config: APIConfig
    private let session: URLSession
    private let tokenProvider: (any AccessTokenProvider)?

    init(config: APIConfig = .current,
         session: URLSession? = nil,
         tokenProvider: (any AccessTokenProvider)? = nil) {
        self.config = config
        self.tokenProvider = tokenProvider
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
        let urlRequest = try await makeURLRequest(request)
        let (body, response) = try await perform(urlRequest)
        return try decode(APIEnvelope<Payload, Meta>.self, from: body, response: response)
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

    private func makeURLRequest<Payload, Meta>(_ request: APIRequest<Payload, Meta>) async throws -> URLRequest {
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

        if request.requiresAuth, let token = await tokenProvider?.accessToken() {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return urlRequest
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
