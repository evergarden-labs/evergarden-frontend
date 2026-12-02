//
//  EGFont.swift
//  evergarden
//
//  글꼴 토큰.
//  - Jua: 화면 제목, 카드 제목, 버튼
//  - Noto Sans KR (400/500/700): 본문, 설명, 라벨
//  - Gaegu: 아카이브 '책' 테마의 손글씨 이야기
//
//  글꼴 파일(.ttf)은 Resources/Fonts에 넣으면 앱 시작 때 `EGFont.registerAll()`이 등록합니다.
//  파일이 없으면 SwiftUI가 시스템 글꼴로 대신 그립니다.
//
import CoreText
import SwiftUI

enum EGFont {
    /// 번들에 있는 .ttf/.otf 글꼴을 모두 등록합니다. 앱 시작 때 한 번 부릅니다.
    /// (Info.plist를 자동 생성하는 프로젝트라 UIAppFonts 대신 코드로 등록)
    static func registerAll() {
        guard !didRegister else { return }
        didRegister = true
        let urls = ["ttf", "otf"].flatMap {
            Bundle.main.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? []
        }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// 여러 번 불러도 한 번만 등록 (앱 시작 + Xcode 미리보기)
    nonisolated(unsafe) private static var didRegister = false

    enum Body {
        case regular, medium, bold

        var postScriptName: String {
            switch self {
            case .regular: return "NotoSansKR-Regular"
            case .medium: return "NotoSansKR-Medium"
            case .bold: return "NotoSansKR-Bold"
            }
        }
    }
}

extension Font {
    /// Jua — 제목 · 버튼용 둥근 글꼴
    static func egDisplay(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("Jua-Regular", size: size, relativeTo: style)
    }

    /// Noto Sans KR — 본문용
    static func egBody(_ size: CGFloat, _ weight: EGFont.Body = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(weight.postScriptName, size: size, relativeTo: style)
    }

    /// Gaegu — 손글씨 (아카이브 책 테마 캡션)
    static func egHandwriting(_ size: CGFloat, bold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(bold ? "Gaegu-Bold" : "Gaegu-Regular", size: size, relativeTo: style)
    }

    // MARK: 자주 쓰는 크기 (디자인 캔버스 기준)

    /// 로그인 화면 로고 58
    static let egLogo = egDisplay(58, relativeTo: .largeTitle)
    /// 탭 화면 제목 30 (여행 플래너, 온보딩 질문)
    static let egScreenTitle = egDisplay(30, relativeTo: .largeTitle)
    /// 상세 · 입력 화면 제목 24 (새 일정)
    static let egPageTitle = egDisplay(24, relativeTo: .title)
    /// 시트 · 확인창 제목 21
    static let egSheetTitle = egDisplay(21, relativeTo: .title2)
    /// 카드 제목 19
    static let egCardTitle = egDisplay(19, relativeTo: .title3)
    /// 통계 숫자 22 (마이페이지 기록 현황)
    static let egStat = egDisplay(22, relativeTo: .title2)

    /// 본문 큰 글자 16 (입력값)
    static let egBodyLarge = egBody(16)
    /// 본문 15 (목록 항목)
    static let egBodyMedium = egBody(15)
    /// 본문 14 (설명)
    static let egBodyRegular = egBody(14, relativeTo: .callout)
    /// 라벨 13 굵게 (입력칸 이름, 섹션 이름)
    static let egLabel = egBody(13, .bold, relativeTo: .subheadline)
    /// 설명 13
    static let egCaption = egBody(13, relativeTo: .subheadline)
    /// 칩 · 안내 12
    static let egCaptionSmall = egBody(12, relativeTo: .caption)
    /// 아주 작은 글자 11 (통계 라벨)
    static let egMicro = egBody(11, relativeTo: .caption2)
}
