//
//  EGBanner.swift
//  evergarden
//
//  안내 배너 (디자인 '모달 · 시트 · 토스트 틀' ⑥)
//  화면 안에 머무는 상태 안내. 모달이 아닙니다. 색으로 종류를 구분합니다.
//    노랑 warning(주의) · 초록 success(진행) · 파랑 info(연결) · 빨강 error(오류)
//
//  사용 예:
//    EGBanner(.warning, "같은 지역은 7일에 한 번만 자라요.")
//    EGBanner(.error, title: "끝나는 날이 시작일보다 빨라요.", "날짜를 다시 골라 주세요.")
//
import SwiftUI

struct EGBanner: View {
    enum Kind {
        case warning, success, info, error

        var tint: Color {
            switch self {
            case .warning: return .EG.warningTint
            case .success: return .EG.successTint
            case .info: return .EG.infoTint
            case .error: return .EG.errorTint
            }
        }

        var line: Color {
            switch self {
            case .warning: return .EG.warningLine
            case .success: return .EG.successLine
            case .info: return .EG.infoLine
            case .error: return .EG.errorLine
            }
        }

        var text: Color {
            switch self {
            case .warning: return .EG.warningText
            case .success: return .EG.successText
            case .info: return .EG.infoText
            case .error: return .EG.errorText
            }
        }

        /// VoiceOver가 앞에 붙여 읽는 종류
        var spokenPrefix: String {
            switch self {
            case .warning: return "주의"
            case .success: return "안내"
            case .info: return "연결"
            case .error: return "오류"
            }
        }
    }

    let kind: Kind
    var title: String? = nil
    let message: String

    init(_ kind: Kind, title: String? = nil, _ message: String) {
        self.kind = kind
        self.title = title
        self.message = message
    }

    var body: some View {
        Text("\(titleText)\(message)")
            .font(.egCaptionSmall)
            .lineSpacing(3)
            .foregroundStyle(kind.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(shape.fill(kind.tint))
            .overlay(shape.strokeBorder(kind.line, lineWidth: 2))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(kind.spokenPrefix). \(title.map { $0 + " " } ?? "")\(message)")
    }

    private var titleText: Text {
        guard let title else { return Text("") }
        return Text(title + " ").font(.egBody(12, .bold, relativeTo: .caption))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }
}

#Preview("안내 배너") {
    let _ = EGFont.registerAll()
    VStack(spacing: 10) {
        EGBanner(.warning, "같은 지역은 7일에 한 번만 자라요.")
        EGBanner(.success, "2박 3일 · 1일차부터 3일차까지 장소를 담을 수 있어요")
        EGBanner(.info, "다시 연결하는 중…")
        EGBanner(.error, title: "끝나는 날이 시작일보다 빨라요.", "날짜를 다시 골라 주세요.")
    }
    .padding(20)
    .frame(maxHeight: .infinity)
    .background(Color.EG.background)
}
