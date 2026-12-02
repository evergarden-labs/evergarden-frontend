//
//  EGChip.swift
//  evergarden
//
//  태그와 칩 (디자인 규칙: 선택 컨트롤 · 배지에는 그림자를 쓰지 않음)
//
//  - EGTag:  누를 수 없는 작은 꼬리표. 지역 이름, D-day, '처음 오셨네요' 같은 상태 표시
//  - EGChip: 누를 수 있는 칩. 고른 것(초록 채움 + ✕)과 추천(점선)을 구분
//
import SwiftUI

// MARK: - 태그 (표시용)

struct EGTag: View {
    enum Tone {
        /// 초록 — 지역, 완료, 안내 (기본)
        case green
        /// 빨강 바탕 흰 글자 — D-day 등 눈에 띄어야 하는 숫자
        case alert
        /// 베이지 — 중립 정보 ('아카이브 없음')
        case neutral
        /// 노랑 — 주의
        case warning

        var fill: Color {
            switch self {
            case .green: return .EG.greenTint
            case .alert: return .EG.badge
            case .neutral: return .EG.surfaceMuted
            case .warning: return .EG.warningTint
            }
        }

        var text: Color {
            switch self {
            case .green: return .EG.greenText
            case .alert: return .EG.textOnDark
            case .neutral: return .EG.textSecondary
            case .warning: return .EG.warningText
            }
        }
    }

    enum Size {
        /// 12 · 카드 안 지역 태그
        case small
        /// 13 · 화면 위쪽 상태 표시
        case medium
    }

    let text: String
    var tone: Tone = .green
    var size: Size = .small

    init(_ text: String, tone: Tone = .green, size: Size = .small) {
        self.text = text
        self.tone = tone
        self.size = size
    }

    var body: some View {
        Text(text)
            .font(size == .small
                  ? .egBody(12, tone == .alert ? .bold : .medium, relativeTo: .caption)
                  : .egBody(13, .bold, relativeTo: .subheadline))
            .foregroundStyle(tone.text)
            .lineLimit(1)
            .padding(.horizontal, size == .small ? 8 : 12)
            .padding(.vertical, size == .small ? 2 : 5)
            .background(Capsule().fill(tone.fill))
    }
}

// MARK: - 칩 (누를 수 있음)

struct EGChip: View {
    enum Style {
        /// 고른 항목. 초록 채움 + 진한 초록 테두리. `onRemove`가 있으면 오른쪽에 ✕
        case selected
        /// 아직 고르지 않은 추천 항목. 크림 바탕 + 점선 테두리
        case suggestion
        /// 필터처럼 켜고 끄는 항목의 꺼진 상태. 크림 바탕 + 흐린 실선 테두리
        case unselected
    }

    let title: String
    var style: Style = .selected
    var action: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil

    init(_ title: String, style: Style = .selected, action: (() -> Void)? = nil, onRemove: (() -> Void)? = nil) {
        self.title = title
        self.style = style
        self.action = action
        self.onRemove = onRemove
    }

    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let action {
                    Button(action: action) { titleText }
                        .buttonStyle(.plain)
                } else {
                    titleText
                }
            }
            .accessibilityAddTraits(style == .selected ? .isSelected : [])

            if let onRemove, style == .selected {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Color.EG.green)
                        // 눈에 보이는 ✕는 작아도 누르는 영역은 넉넉하게
                        .frame(width: 24, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(title) 빼기")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, onRemove != nil && style == .selected ? 2 : 12)
        .background(Capsule().fill(fill))
        .overlay(border)
    }

    private var titleText: some View {
        Text(title)
            .font(.egBody(13, .bold, relativeTo: .subheadline))
            .foregroundStyle(style == .selected ? Color.EG.greenText : Color.EG.textBody)
            .lineLimit(1)
            .frame(minHeight: 34)
    }

    private var fill: Color {
        style == .selected ? .EG.greenTint : .EG.surface
    }

    @ViewBuilder
    private var border: some View {
        switch style {
        case .selected:
            Capsule().strokeBorder(Color.EG.green, lineWidth: 2)
        case .suggestion:
            Capsule().strokeBorder(Color.EG.lineDashed, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
        case .unselected:
            Capsule().strokeBorder(Color.EG.lineMuted, lineWidth: 2)
        }
    }
}

#Preview("태그 · 칩") {
    let _ = EGFont.registerAll()
    VStack(alignment: .leading, spacing: 16) {
        Text("태그").font(.egLabel).foregroundStyle(Color.EG.green)
        HStack(spacing: 5) {
            EGTag("부산 해운대구")
            EGTag("D-20", tone: .alert)
            EGTag("아카이브 없음", tone: .neutral)
            EGTag("쿨다운 중", tone: .warning)
        }
        EGTag("처음 오셨네요", size: .medium)

        Text("칩").font(.egLabel).foregroundStyle(Color.EG.green)
        HStack(spacing: 6) {
            EGChip("제주 제주시", onRemove: {})
            EGChip("제주 서귀포시", onRemove: {})
        }
        HStack(spacing: 6) {
            Text("자주 가는 곳").font(.egCaptionSmall).foregroundStyle(Color.EG.textSecondary)
            EGChip("부산 해운대구", style: .suggestion, action: {})
            EGChip("강원 강릉시", style: .suggestion, action: {})
        }
        HStack(spacing: 6) {
            EGChip("전체", style: .selected, action: {})
            EGChip("인기", style: .unselected, action: {})
        }
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Color.EG.background)
}
