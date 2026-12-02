//
//  EGButtonStyle.swift
//  evergarden
//
//  버튼 규칙 (디자인 캔버스 '버튼 규칙' 노트):
//  - 2px 진한 갈색 테두리 + 아래로 떨어지는 단단한 그림자
//    (높이 50 이상 큰 버튼은 4px, 작은 버튼은 3px)
//  - 색으로 역할 구분: 주요(분홍) · 확인/진행(초록) · 보조(크림) · 위험(빨강)
//  - 비활성: 그림자 없음, 바탕 #E8D9C7 · 테두리 #C9B49B
//  - 누르면 그림자 깊이만큼 아래로 눌림
//
//  카드 · 칩 · 탭 · 입력칸은 버튼이 아니므로 이 스타일을 쓰지 않습니다(그림자 금지).
//
//  사용 예:
//    Button("일정 만들기") { ... }
//        .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
//
import SwiftUI

struct EGButtonStyle: ButtonStyle {
    enum Role {
        /// 주요 동작 (분홍)
        case primary
        /// 확인 · 진행 · 만들기 · 가져오기 (초록)
        case confirm
        /// 보조 동작 (크림)
        case secondary
        /// 삭제 등 되돌릴 수 없는 동작 (빨강)
        case danger
    }

    enum Size {
        /// 56 · 화면 맨 아래 주 버튼
        case large
        /// 50 · 시트 · 확인창 버튼
        case medium
        /// 44 · 헤더 버튼, 다시 시도
        case small

        var height: CGFloat {
            switch self {
            case .large: return 56
            case .medium: return 50
            case .small: return 44
            }
        }

        var shadowDepth: CGFloat { self == .small ? 3 : 4 }

        var font: Font {
            switch self {
            case .large: return .egDisplay(19, relativeTo: .headline)
            case .medium: return .egDisplay(17, relativeTo: .headline)
            case .small: return .egDisplay(16, relativeTo: .subheadline)
            }
        }

        var horizontalPadding: CGFloat { self == .small ? 16 : 20 }
    }

    var role: Role = .primary
    var size: Size = .medium
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        EGButtonBody(configuration: configuration, role: role, size: size, fullWidth: fullWidth)
    }
}

private struct EGButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let role: EGButtonStyle.Role
    let size: EGButtonStyle.Size
    let fullWidth: Bool

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        let depth = size.shadowDepth

        configuration.label
            .font(size.font)
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, size.horizontalPadding)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: size.height)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(line, lineWidth: 2))
            .offset(y: pressed ? depth : 0)
            // 단단한 그림자: 원래 자리에서 depth만큼 내려간 갈색 캡슐 (레이아웃 크기에는 포함하지 않음)
            .background(
                Capsule()
                    .fill(Color.EG.outline)
                    .offset(y: depth)
                    .opacity(isEnabled ? 1 : 0)
            )
            .contentShape(Capsule())
            .animation(.easeOut(duration: 0.08), value: pressed)
    }

    private var background: Color {
        guard isEnabled else { return .EG.buttonDisabled }
        switch role {
        case .primary: return .EG.buttonPrimary
        case .confirm: return .EG.buttonConfirm
        case .secondary: return .EG.surface
        case .danger: return .EG.buttonDanger
        }
    }

    private var foreground: Color {
        guard isEnabled else { return .EG.onButtonDisabled }
        switch role {
        case .primary: return .EG.textTitle
        case .confirm: return .EG.onButtonConfirm
        case .secondary: return .EG.textBody
        case .danger: return .EG.onButtonDanger
        }
    }

    private var line: Color {
        isEnabled ? .EG.outline : .EG.buttonDisabledLine
    }
}

/// 원형 아이콘 버튼 (알림 종 등). 바탕이 있는 아이콘 버튼도 같은 테두리·그림자 규칙을 따릅니다.
/// 바탕 없는 뒤로가기 · 닫기 화살표는 예외이므로 이 스타일을 쓰지 않습니다.
/// 아이콘만 있으니 `accessibilityLabel`을 꼭 붙여 주세요.
struct EGIconButtonStyle: ButtonStyle {
    var diameter: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        EGIconButtonBody(configuration: configuration, diameter: diameter)
    }
}

private struct EGIconButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let diameter: CGFloat

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        let depth: CGFloat = 3

        configuration.label
            .foregroundStyle(isEnabled ? Color.EG.textBody : Color.EG.onButtonDisabled)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(isEnabled ? Color.EG.surface : Color.EG.buttonDisabled))
            .overlay(Circle().strokeBorder(isEnabled ? Color.EG.outline : Color.EG.buttonDisabledLine, lineWidth: 2))
            .offset(y: pressed ? depth : 0)
            .background(
                Circle()
                    .fill(Color.EG.outline)
                    .offset(y: depth)
                    .opacity(isEnabled ? 1 : 0)
            )
            .contentShape(Circle())
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

extension ButtonStyle where Self == EGButtonStyle {
    static func eg(_ role: EGButtonStyle.Role = .primary,
                   size: EGButtonStyle.Size = .medium,
                   fullWidth: Bool = false) -> EGButtonStyle {
        EGButtonStyle(role: role, size: size, fullWidth: fullWidth)
    }
}

extension ButtonStyle where Self == EGIconButtonStyle {
    static var egIcon: EGIconButtonStyle { EGIconButtonStyle() }
}

// MARK: - 미리보기

#Preview("버튼") {
    // 미리보기는 앱 시작 코드를 거치지 않으므로 여기서 글꼴을 등록
    let _ = EGFont.registerAll()
    ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            Text("역할").font(.egLabel).foregroundStyle(Color.EG.green)
            Button("일정 만들기") {}.buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            Button("가져오기") {}.buttonStyle(.eg(.confirm, size: .large, fullWidth: true))
            HStack(spacing: 8) {
                Button("취소") {}.buttonStyle(.eg(.secondary, fullWidth: true))
                Button("삭제") {}.buttonStyle(.eg(.danger, fullWidth: true))
            }

            Text("크기").font(.egLabel).foregroundStyle(Color.EG.green)
            HStack(spacing: 10) {
                Button("+ 새 일정") {}.buttonStyle(.eg(.confirm, size: .small))
                Button("다시 시도") {}.buttonStyle(.eg(.primary, size: .small))
                Button("프로필 수정") {}.buttonStyle(.eg(.secondary, size: .small))
            }

            Text("비활성").font(.egLabel).foregroundStyle(Color.EG.green)
            Button("정원 입장하기") {}
                .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
                .disabled(true)

            Text("아이콘 버튼").font(.egLabel).foregroundStyle(Color.EG.green)
            Button {} label: {
                Image(systemName: "bell")
                    .font(.system(size: 18, weight: .semibold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("알림")

            Text("글꼴").font(.egLabel).foregroundStyle(Color.EG.green)
            Text("여행 플래너").font(.egScreenTitle).foregroundStyle(Color.EG.textTitle)
            Text("부산 바다 산책").font(.egCardTitle).foregroundStyle(Color.EG.textTitle)
            Text("2026.12.19 – 12.20 · 1박 2일").font(.egCaption).foregroundStyle(Color.EG.textSecondary)
            Text("바다를 보며 쓴 이야기").font(.egHandwriting(18)).foregroundStyle(Color.EG.textBody)
        }
        .padding(20)
    }
    .background(Color.EG.background)
}
