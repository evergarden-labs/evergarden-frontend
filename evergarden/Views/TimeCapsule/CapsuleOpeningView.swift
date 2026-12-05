//
//  CapsuleOpeningView.swift
//  evergarden
//
//  캡슐을 여는 연출 (TC-05) — 디자인 캔버스 '타임캡슐 상세 · 여는 중'
//  열기 요청을 보내는 동안 2.4초 한 바퀴로 되풀이해요
//  - 병이 흔들리고(0 ~ 50%) · 뚜껑이 날아가고(45 ~ 70%) · 편지가 올라오고(50 ~ 75%) · 반짝여요
//  - '동작 줄이기'를 켰으면 움직이지 않고 편지가 나온 모습만 보여 줘요
//
import SwiftUI

struct CapsuleOpeningView: View {
    /// "1년" — "1년 동안 묻혀 있던 편지를 꺼내고 있어요"
    let span: String

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let cycle: Double = 2.4

    var body: some View {
        ZStack {
            Color(hex: "#2E4F74").ignoresSafeArea()
            VStack(spacing: 40) {
                TimelineView(.animation(paused: reduceMotion)) { context in
                    let t = reduceMotion ? 0.8 : context.date.timeIntervalSinceReferenceDate
                        .truncatingRemainder(dividingBy: Self.cycle) / Self.cycle
                    scene(t)
                }
                .frame(width: 200, height: 220)
                .accessibilityHidden(true)

                VStack(spacing: 8) {
                    Text("캡슐을 여는 중…")
                        .font(.egDisplay(26))
                        .foregroundStyle(Color(hex: "#FFF6E4"))
                    Text("\(span) 동안 묻혀 있던 편지를 꺼내고 있어요")
                        .font(.egBody(14))
                        .foregroundStyle(Color(hex: "#DCE7F3"))
                }
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
            .padding(.bottom, 60)
        }
    }

    // MARK: - 장면 (200 × 220, 디자인 좌표 그대로)

    private func scene(_ t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            sparkle(t, delay: 0, x: 30, y: 0, size: 14, color: "#FFE7A8")
            sparkle(t, delay: 0.15, x: 164, y: 20, size: 10, color: "#FFD36E")
            sparkle(t, delay: 0.3, x: 10, y: 70, size: 8, color: "#FFF6E4")
            sparkle(t, delay: 0.2, x: 180, y: 92, size: 12, color: "#FFE7A8")
            jar(t)
                .frame(width: 120, height: 150, alignment: .topLeading)
                .rotationEffect(.degrees(Self.curve(t, [(0, 0), (0.1, -6), (0.2, 6), (0.3, -5), (0.4, 5), (0.5, 0), (1, 0)])),
                                anchor: .bottom)
                .offset(x: 40, y: 70)
        }
        .frame(width: 200, height: 220, alignment: .topLeading)
    }

    private func jar(_ t: Double) -> some View {
        ZStack(alignment: .topLeading) {
            // 편지 — 병 안에서 위로
            Color(hex: "#FFFDF6")
                .overlay {
                    Canvas { context, size in
                        var y: CGFloat = 13
                        while y < size.height {
                            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color(hex: "#EEE3CF")))
                            y += 14
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color(hex: "#D7C6AF"), lineWidth: 2))
                .frame(width: 84, height: 100)
                .opacity(Self.curve(t, [(0, 0), (0.5, 0), (0.75, 1), (1, 1)]))
                .offset(x: 18, y: 20 + Self.curve(t, [(0, 40), (0.5, 40), (0.75, -96), (1, -96)]))

            // 병 몸통 · 봉랍
            UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 22, bottomTrailingRadius: 22, topTrailingRadius: 10)
                .fill(Color(hex: "#F9D58C"))
                .overlay(alignment: .trailing) {
                    Color.black.opacity(0.08).frame(width: 12)
                }
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 22, bottomTrailingRadius: 22, topTrailingRadius: 10))
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 22, bottomTrailingRadius: 22, topTrailingRadius: 10)
                    .strokeBorder(Color.EG.outline, lineWidth: 3))
                .overlay(alignment: .top) {
                    Circle()
                        .fill(Color(hex: "#C2554B"))
                        .overlay(Circle().strokeBorder(Color(hex: "#8E3B3B"), lineWidth: 2))
                        .frame(width: 28, height: 28)
                        .padding(.top, 30)
                }
                .frame(width: 120, height: 116)
                .offset(y: 34)

            // 뚜껑 — 왼쪽 아래를 축으로 날아가요
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(hex: "#E9A93F"))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.EG.outline, lineWidth: 3))
                .frame(width: 136, height: 28)
                .rotationEffect(.degrees(Self.curve(t, [(0, 0), (0.45, 0), (0.7, -24), (1, -24)])),
                                anchor: UnitPoint(x: 0.1, y: 1))
                .offset(x: -8, y: 14 + Self.curve(t, [(0, 0), (0.45, 0), (0.7, -70), (1, -70)]))
                .opacity(Self.curve(t, [(0, 1), (0.45, 1), (0.7, 0), (1, 0)]))
        }
    }

    private func sparkle(_ t: Double, delay: Double, x: CGFloat, y: CGFloat, size: CGFloat, color: String) -> some View {
        let local = (t - delay / Self.cycle + 1).truncatingRemainder(dividingBy: 1)
        return Rectangle()
            .fill(Color(hex: color))
            .frame(width: size, height: size)
            .scaleEffect(Self.curve(local, [(0, 0.4), (0.5, 0.4), (0.7, 1.2), (1, 1)]))
            .opacity(Self.curve(local, [(0, 0), (0.5, 0), (0.7, 1), (1, 0)]))
            .offset(x: x, y: y)
    }

    /// 키프레임 사이를 부드럽게 이어요 (ease-in-out)
    private static func curve(_ t: Double, _ frames: [(Double, Double)]) -> Double {
        guard let first = frames.first else { return 0 }
        if t <= first.0 { return first.1 }
        for (a, b) in zip(frames, frames.dropFirst()) where t <= b.0 {
            let span = b.0 - a.0
            guard span > 0 else { return b.1 }
            let p = (t - a.0) / span
            let eased = p * p * (3 - 2 * p)
            return a.1 + (b.1 - a.1) * eased
        }
        return frames.last?.1 ?? 0
    }
}
