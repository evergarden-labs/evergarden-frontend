//
//  LegalLinks.swift
//  evergarden
//
//  이용약관 · 개인정보 처리방침 주소 — 원문은 저장소의 legal/ 폴더
//  공개 주소(GitHub Pages 등)가 정해지면 아래 두 줄만 채우면 돼요.
//  비어 있으면 로그인 화면에서 링크 없이 글자만 보여요 (없는 주소로 보내지 않게)
//
import SwiftUI

nonisolated enum LegalLinks {
    /// 이용약관 (legal/terms-of-service.md)
    static let terms: URL? = nil
    /// 개인정보 처리방침 (legal/privacy-policy.md) — App Store Connect에도 같은 주소를 적어요
    static let privacy: URL? = nil

    /// "계속하면 이용약관 및 개인정보 처리방침에 동의하게 됩니다." — 주소가 있는 말만 링크로
    static var consentNotice: AttributedString {
        var text = AttributedString("계속하면 ")
        text += linked("이용약관", terms)
        text += AttributedString(" 및 ")
        text += linked("개인정보 처리방침", privacy)
        text += AttributedString("에 동의하게 됩니다.")
        return text
    }

    private static func linked(_ title: String, _ url: URL?) -> AttributedString {
        var part = AttributedString(title)
        if let url {
            part.link = url
            part.underlineStyle = .single
        }
        return part
    }
}
