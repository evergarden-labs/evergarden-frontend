//
//  EGCard.swift
//  evergarden
//
//  카드 = 눌러서 들어가도 버튼이 아니라 '표면'. 그림자를 쓰지 않습니다.
//
//  - standard:   크림 바탕 + 연한 테두리 (마이페이지 기록 현황, 메뉴 목록)
//  - emphasized: 크림 바탕 + 진한 갈색 테두리 (다가오는 여행처럼 눈에 띄어야 하는 카드)
//  - muted:      가라앉은 바탕 + 흐린 테두리 (지난 여행처럼 한 발 물러난 카드)
//
//  사용 예:
//    VStack { ... }
//        .egCard()
//    HStack { ... }
//        .egCard(.emphasized, radius: 20)
//
import SwiftUI

enum EGCardStyle {
    case standard
    case emphasized
    case muted

    var fill: Color {
        switch self {
        case .standard, .emphasized: return .EG.surface
        case .muted: return .EG.surfaceSunken
        }
    }

    var line: Color {
        switch self {
        case .standard: return .EG.lineSoft
        case .emphasized: return .EG.outline
        case .muted: return .EG.lineMuted
        }
    }
}

private struct EGCardModifier: ViewModifier {
    let style: EGCardStyle
    let padding: CGFloat
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background(shape.fill(style.fill))
            .overlay(shape.strokeBorder(style.line, lineWidth: 2))
            .contentShape(shape)
    }
}

extension View {
    /// 카드 표면을 입힙니다. 너비를 꽉 채우려면 앞에 `.frame(maxWidth: .infinity, alignment: .leading)`을 붙이세요.
    func egCard(_ style: EGCardStyle = .standard, padding: CGFloat = 12, radius: CGFloat = 18) -> some View {
        modifier(EGCardModifier(style: style, padding: padding, radius: radius))
    }
}

/// 카드를 눌러서 들어가는 버튼용 스타일. 눌렀을 때 살짝 어두워지기만 하고 그림자나 눌림은 없습니다.
struct EGCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == EGCardButtonStyle {
    static var egCard: EGCardButtonStyle { EGCardButtonStyle() }
}

#Preview("카드") {
    let _ = EGFont.registerAll()
    VStack(alignment: .leading, spacing: 12) {
        Button {} label: {
            VStack(alignment: .leading, spacing: 5) {
                Text("부산 바다 산책").font(.egCardTitle).foregroundStyle(Color.EG.textTitle)
                Text("2026.12.19 – 12.20 · 1박 2일").font(.egCaption).foregroundStyle(Color.EG.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .egCard(.emphasized, radius: 20)
        }
        .buttonStyle(.egCard)

        VStack(alignment: .leading, spacing: 8) {
            Text("기록").font(.egLabel).foregroundStyle(Color.EG.green)
            Text("7 아카이브 · 4 일정 · 14 방문 지역").font(.egCaption).foregroundStyle(Color.EG.textBody)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .egCard()

        HStack {
            Text("경주 봄 소풍").font(.egBody(15, .bold)).foregroundStyle(Color.EG.textBody)
            Spacer()
            Text("2026.04.03").font(.egCaptionSmall).foregroundStyle(Color.EG.textSecondary)
        }
        .egCard(.muted, padding: 12)
    }
    .padding(20)
    .frame(maxHeight: .infinity)
    .background(Color.EG.background)
}
