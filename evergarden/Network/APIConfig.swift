//
//  APIConfig.swift
//  evergarden
//
//  서버 주소 설정.
//
//  ⚠️ 명세(evergardenapi.yaml servers)에는 `/api/v1`이 붙어 있지만,
//     실제 백엔드 코드에는 접두어가 없습니다(컨트롤러가 `/archives` 등으로 바로 시작, context-path 없음).
//     지금은 실제 코드 기준으로 접두어 없이 둡니다. 백엔드에 접두어가 생기면 `basePath`만 바꾸면 됩니다.
//
import Foundation

nonisolated struct APIConfig: Sendable {
    /// 예) http://localhost:8080
    let host: URL
    /// 예) "" 또는 "/api/v1"
    let basePath: String
    /// 요청 한 번의 제한 시간(초)
    var timeout: TimeInterval = 20

    var baseURL: URL {
        basePath.isEmpty ? host : host.appending(path: basePath)
    }

    /// 로컬 백엔드 (`./gradlew bootRun` 또는 docker-compose)
    /// - 시뮬레이터: 맥의 localhost로 바로 연결됩니다.
    /// - 실기기: localhost가 아니라 맥의 IP(예: http://192.168.0.10:8080)로 바꾸고,
    ///   http 접속 허용(ATS 예외)이 필요합니다.
    static let local = APIConfig(host: URL(string: "http://localhost:8080")!, basePath: "")

    /// 운영 서버 — 백엔드 Caddyfile의 사이트 주소 (Caddy가 https를 붙여 앱 컨테이너로 넘겨요)
    /// 협업 WebSocket 주소는 서버가 세션 응답(websocketUrl)으로 알려 줘서 여기엔 없어요
    static let production = APIConfig(host: URL(string: "https://evergarden-api.space")!, basePath: "")

    /// 지금 앱이 쓰는 설정
    /// - Debug: 로컬 백엔드. Xcode › Scheme › Run › Arguments › Environment Variables에
    ///   `EG_API_HOST`(예: https://evergarden-api.space)를 넣으면 그 서버로 붙어요
    /// - Release(TestFlight · 앱스토어): 운영 서버
    static var current: APIConfig {
        #if DEBUG
        if let override = ProcessInfo.processInfo.environment["EG_API_HOST"],
           let host = URL(string: override), host.scheme != nil {
            return APIConfig(host: host, basePath: "")
        }
        return .local
        #else
        return .production
        #endif
    }
}
