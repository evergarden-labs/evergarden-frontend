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

    private static func value(for key: String) -> String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // 빈 값이거나, 빌드 변수가 치환되지 않은 채 남은 경우("$(…)")는 없는 것으로 봄
        guard !trimmed.isEmpty, !trimmed.hasPrefix("$(") else { return nil }
        return trimmed
    }
}
