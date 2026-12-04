//
//  ArchiveRealtime.swift
//  evergarden
//
//  아카이브 실시간 공동 편집 연결 (ARCH-12 · ADR-051 · 백엔드 docs/realtime-editing.md)
//  - 저장은 전부 HTTP. 이 연결은 "누가 무엇을 바꿨다"는 알림만 받아요
//  - GET .../collaboration/session → STOMP CONNECT(Authorization: Bearer) → SUBSCRIBE /topic/archives/{id}
//  - 30초마다 /app/archives/{id}/ping (60초 없으면 서버가 나간 것으로 봐요)
//  - 끊기면 1 · 2 · 4 · 8 · … 최대 30초 간격으로 다시 붙고, 붙기 전에 아카이브를 통째로 다시 받아요
//    (서버는 변경 이력을 남기지 않아요)
//  - 로그인 토큰이 없으면(개발용 devuser) 연결하지 않아요 — 편집은 HTTP로 그대로 돼요
//
//  STOMP는 글자 프레임이라 라이브러리 없이 URLSessionWebSocketTask로 직접 주고받아요.
//
import Foundation
import Observation

/// 서버가 보내는 알림 한 건 — 봉투 `{type, archiveId, actor, occurredAt, payload}`
nonisolated struct ArchiveRealtimeEvent: Sendable {
    nonisolated enum Kind: Sendable {
        case itemsAdded([ArchiveItem])
        case itemUpdated(ArchiveItem)
        case itemRemoved(Int64)
        case layoutReplaced([ArchiveItem])
        case coverChanged
        case archiveUpdated
        case decorationAdded(ArchiveDecoration)
        case decorationUpdated(ArchiveDecoration)
        case decorationRemoved(Int64)
        case collaborationClosed
        case editorJoined(Collaborator)
        case editorLeft(Int64)
    }

    struct Actor: Decodable, Sendable {
        let userId: Int64
        let nickname: String
    }

    let kind: Kind
    let actor: Actor?

    /// MESSAGE 본문(JSON)을 읽음. 모르는 type이면 nil
    static func decode(_ data: Data) -> ArchiveRealtimeEvent? {
        let decoder = APIDateCoding.makeDecoder()
        guard let head = try? decoder.decode(Head.self, from: data) else { return nil }
        func payload<P: Decodable>(_ type: P.Type) -> P? {
            try? decoder.decode(Body<P>.self, from: data).payload
        }
        let kind: Kind?
        switch head.type {
        case "item.added": kind = payload([ArchiveItem].self).map(Kind.itemsAdded)
        case "item.updated": kind = payload(ArchiveItem.self).map(Kind.itemUpdated)
        case "item.removed": kind = payload(ItemRef.self).map { .itemRemoved($0.itemId) }
        case "layout.replaced": kind = payload([ArchiveItem].self).map(Kind.layoutReplaced)
        case "cover.changed": kind = .coverChanged
        case "archive.updated": kind = .archiveUpdated
        case "decoration.added": kind = payload(ArchiveDecoration.self).map(Kind.decorationAdded)
        case "decoration.updated": kind = payload(ArchiveDecoration.self).map(Kind.decorationUpdated)
        case "decoration.removed": kind = payload(DecorationRef.self).map { .decorationRemoved($0.decorationId) }
        case "collaboration.closed": kind = .collaborationClosed
        case "editor.joined": kind = payload(Collaborator.self).map(Kind.editorJoined)
        case "editor.left": kind = payload(UserRef.self).map { .editorLeft($0.userId) }
        default: kind = nil
        }
        return kind.map { ArchiveRealtimeEvent(kind: $0, actor: head.actor) }
    }

    private struct Head: Decodable {
        let type: String
        let actor: Actor?
    }

    private struct Body<P: Decodable>: Decodable {
        let payload: P
    }

    private struct ItemRef: Decodable { let itemId: Int64 }
    private struct DecorationRef: Decodable { let decorationId: Int64 }
    private struct UserRef: Decodable { let userId: Int64 }
}

@Observable
final class ArchiveRealtime {
    enum State: Equatable {
        /// 연결 안 함 (함께 편집하지 않거나 화면을 떠남)
        case idle
        case connecting
        case live
        /// 끊겨서 다시 붙는 중
        case reconnecting
        /// 붙을 수 없음 — 토큰 없음(개발용) · 권한 없음 · 공동 편집 종료
        case unavailable
    }

    private(set) var state: State = .idle
    /// 지금 접속한 사람 (userId 기준 한 번씩)
    private(set) var activeEditors: [Collaborator] = []

    @ObservationIgnored private let archiveId: Int64
    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let authenticator: any RequestAuthenticator
    @ObservationIgnored private var task: URLSessionWebSocketTask?
    @ObservationIgnored private var runner: Task<Void, Never>?

    /// 알림을 받으면
    @ObservationIgnored var onEvent: ((ArchiveRealtimeEvent) -> Void)?
    /// 다시 붙기 직전 — 아카이브를 통째로 다시 받아요
    @ObservationIgnored var onResync: (() async -> Void)?

    init(archiveId: Int64, client: APIClient = .shared, authenticator: any RequestAuthenticator = AuthSession.shared) {
        self.archiveId = archiveId
        self.client = client
        self.authenticator = authenticator
    }

    // MARK: - 시작 · 끝

    func start() {
        guard runner == nil else { return }
        runner = Task { [weak self] in await self?.run() }
    }

    func stop() {
        runner?.cancel()
        runner = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        state = .idle
        activeEditors = []
    }

    // MARK: - 연결 고리

    private func run() async {
        var attempt = 0
        while !Task.isCancelled {
            state = attempt == 0 ? .connecting : .reconnecting
            do {
                try await connectAndListen(resync: attempt > 0)
                // 서버가 정상적으로 닫음 → 다시 붙어요
            } catch is RealtimeStop {
                state = .unavailable
                activeEditors = []
                return
            } catch {
                guard !Task.isCancelled else { return }
            }
            activeEditors = []
            attempt += 1
            let delay = min(30, 1 << min(attempt - 1, 5))
            try? await Task.sleep(for: .seconds(delay))
        }
    }

    /// 다시 시도해도 소용없는 경우
    private struct RealtimeStop: Error {}

    private func connectAndListen(resync: Bool) async throws {
        guard let token = await authenticator.accessToken() else { throw RealtimeStop() }
        let session: CollaborationSession
        do {
            session = try await client.data(.collaborationSession(archiveId: archiveId))
        } catch let error as APIError {
            // 403 NOT_COLLABORATOR · COLLABORATION_CLOSED 같은 건 다시 붙어도 안 돼요
            if error.code == .collaborationClosed || error.code == .notCollaborator || error.code == .notResourceOwner
                || error.code == .archiveNotFound {
                throw RealtimeStop()
            }
            throw error
        }
        if resync { await onResync?() }

        let socket = URLSession.shared.webSocketTask(with: session.websocketUrl)
        task = socket
        socket.resume()
        defer { socket.cancel(with: .goingAway, reason: nil) }

        try await socket.send(.string(StompFrame.connect(host: session.websocketUrl.host() ?? "localhost", token: token)))
        // CONNECTED가 올 때까지 (서버가 거절하면 ERROR 프레임 뒤 끊어요)
        while true {
            let frame = try await receiveFrame(socket)
            if frame?.command == "CONNECTED" { break }
            if frame?.command == "ERROR" { throw RealtimeStop() }
        }
        try await socket.send(.string(StompFrame.subscribe(id: "sub-0", destination: session.topic)))
        activeEditors = session.activeEditors
        state = .live

        let ping = Task { [archiveId] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled else { return }
                try? await socket.send(.string(StompFrame.send(destination: "/app/archives/\(archiveId)/ping")))
            }
        }
        defer { ping.cancel() }

        while !Task.isCancelled {
            guard let frame = try await receiveFrame(socket) else { continue }
            switch frame.command {
            case "MESSAGE":
                if let event = ArchiveRealtimeEvent.decode(Data(frame.body.utf8)) { handle(event) }
            case "ERROR":
                // 구독 거절(권한 없음 등) — 다시 붙어 봐요. 권한이 정말 없으면 session 단계에서 멈춰요
                throw URLError(.networkConnectionLost)
            default:
                break
            }
        }
    }

    private func handle(_ event: ArchiveRealtimeEvent) {
        switch event.kind {
        case .editorJoined(let collaborator):
            activeEditors.removeAll { $0.userId == collaborator.userId }
            activeEditors.append(collaborator)
        case .editorLeft(let userId):
            activeEditors.removeAll { $0.userId == userId }
        default:
            break
        }
        onEvent?(event)
    }

    /// 웹소켓 메시지 하나 → STOMP 프레임 (하트비트 줄바꿈은 nil)
    private func receiveFrame(_ socket: URLSessionWebSocketTask) async throws -> StompFrame? {
        let message = try await socket.receive()
        let text: String
        switch message {
        case .string(let value): text = value
        case .data(let data): text = String(decoding: data, as: UTF8.self)
        @unknown default: return nil
        }
        return StompFrame(text)
    }
}

// MARK: - STOMP 1.2 프레임

nonisolated struct StompFrame: Sendable {
    let command: String
    let headers: [String: String]
    let body: String

    /// "COMMAND\nkey:value\n\nbody\0"
    init?(_ raw: String) {
        let trimmed = raw.replacingOccurrences(of: "\0", with: "")
        let lines = trimmed.split(separator: "\n", omittingEmptySubsequences: false)
        guard let first = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return nil }
        command = lines[first].trimmingCharacters(in: .whitespacesAndNewlines)
        var headers: [String: String] = [:]
        var index = first + 1
        while index < lines.count, !lines[index].isEmpty {
            let line = lines[index]
            if let colon = line.firstIndex(of: ":") {
                headers[String(line[..<colon])] = String(line[line.index(after: colon)...])
            }
            index += 1
        }
        self.headers = headers
        body = index + 1 < lines.count ? lines[(index + 1)...].joined(separator: "\n") : ""
    }

    static func connect(host: String, token: String) -> String {
        "CONNECT\naccept-version:1.2\nhost:\(host)\nheart-beat:0,0\nAuthorization:Bearer \(token)\n\n\0"
    }

    static func subscribe(id: String, destination: String) -> String {
        "SUBSCRIBE\nid:\(id)\ndestination:\(destination)\n\n\0"
    }

    static func send(destination: String) -> String {
        "SEND\ndestination:\(destination)\ncontent-length:0\n\n\0"
    }
}
