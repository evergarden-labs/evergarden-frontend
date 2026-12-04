//
//  AppSecrets.swift
//  evergarden
//
//  빌드할 때 Config/Secrets.xcconfig → Info.plist로 들어간 키를 읽습니다.
//  키 값은 코드에 직접 쓰지 않습니다 (저장소가 공개일 수 있음).
//
import Foundation

nonisolated enum AppSecrets {
    /// 카카오 네이티브 앱 키. Secrets.xcconfig에 없으면 nil
    static var kakaoNativeAppKey: String? {
        value(for: "KakaoNativeAppKey")
    }

    /// 네이버 로그인 설정. 클라이언트 ID·시크릿·URL 스킴이 모두 있어야 값이 있음
    static var naver: (clientID: String, clientSecret: String, urlScheme: String)? {
        guard let id = value(for: "NaverClientID"),
              let secret = value(for: "NaverClientSecret"),
              let scheme = value(for: "NaverURLScheme") else { return nil }
        return (id, secret, scheme)
    }

    /// 구글 iOS 클라이언트 ID 전체 ("…apps.googleusercontent.com"). 설정이 없으면 nil
    static var googleClientID: String? {
        googleClientIDPrefix.map { "\($0).apps.googleusercontent.com" }
    }

    /// 구글 클라이언트 ID 앞부분. 실수로 전체 ID를 넣었어도 뒷부분을 떼고 돌려줌
    static var googleClientIDPrefix: String? {
        guard let raw = value(for: "GoogleClientIDPrefix") else { return nil }
        let suffix = ".apps.googleusercontent.com"
        return raw.hasSuffix(suffix) ? String(raw.dropLast(suffix.count)) : raw
    }

    /// Info.plist에 등록된 URL 스킴 목록
    static var registeredURLSchemes: [String] {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        return types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
    }

    private static func value(for key: String) -> String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // 빈 값이거나, 빌드 변수가 치환되지 않은 채 남은 경우("$(…)")는 없는 것으로 봄
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else { return nil }
        return trimmed
    }
}
