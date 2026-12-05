//
//  GardenRewardView.swift
//  evergarden
//
//  지역 인증 보상 (GARDEN-02) — 디자인 캔버스 '지역 인증 보상'
//  인증이 정원에 남긴 결과를 크게 보여 줘요. 그 지역에 식물이 없으면(NONE) 띄우지 않아요
//  - 해금: '새 식물을 얻었어요!' · 1단계 새싹
//  - 성장: '○○이 자랐어요!' · 이전 → 지금 단계 (새로 찬 칸은 노랑)
//  - 다 자람(쿨다운인데 다음 성장 없음): '○○가 다 자랐어요'
//  - 쿨다운: '인증 완료!' · 쉬는 중 · 다시 키울 수 있는 날
//  위: '부산 · 2026.12.05 방문 인증' 도장, 아래: '정원에서 보기' / '정원 보러 가기' · '도감에서 보기' · '지도로 돌아가기'
//
import SwiftUI

struct GardenRewardView: View {
    let result: RegionVisitResult
    /// 지역 이름 줄임말 (시/도)
    let regionName: String
    let goGarden: () -> Void
    let goCollection: () -> Void
    let backToMap: () -> Void

    var body: some View {
        if let reward = result.reward, let plant = reward.gardenObject {
            let content = RewardContent(result: result, reward: reward, plant: plant, region: regionName)
            VStack(spacing: 18) {
                Text("\(regionName) · \(GardenView.dayText(result.verifiedAt)) 방문 인증")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color(hex: "#FFF1DC"))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .overlay(Capsule().strokeBorder(Color(hex: "#FFF1DC").opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                card(content, plant: plant)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background { backdrop }
        }
    }

    // MARK: - 배경 (어둡게 깐 정원 + 반짝이)

    private var backdrop: some View {
        ZStack {
            Color(hex: "#1F3A55")
            Image("garden_bg")
                .resizable()
                .interpolation(.none)
                .scaledToFill()
                .opacity(0.35)
            Color(red: 24 / 255, green: 40 / 255, blue: 60 / 255).opacity(0.55)
            GeometryReader { proxy in
                let sx = proxy.size.width / 390, sy = proxy.size.height / 844
                ForEach(Self.sparkles.indices, id: \.self) { index in
                    let s = Self.sparkles[index]
                    Rectangle()
                        .fill(Color(hex: s.gold ? "#FFD36E" : "#FFE7A8"))
                        .frame(width: s.size, height: s.size)
                        .position(x: s.x * sx, y: s.y * sy)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private static let sparkles: [(x: CGFloat, y: CGFloat, size: CGFloat, gold: Bool)] = [
        (56, 136, 8, false), (345, 51, 6, true), (28, 44, 8, false),
        (69, 249, 6, true), (33, 703, 6, false), (354, 734, 8, true),
    ]

    // MARK: - 카드

    private func card(_ content: RewardContent, plant: GardenObject) -> some View {
        VStack(spacing: 12) {
            Image(content.imageName)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 128, height: 128)
                .frame(width: 160, height: 160)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(hex: "#8CC47E")))
                .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 3))
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(hex: "#2F5A27")).offset(y: 5))
                .background(RoundedRectangle(cornerRadius: 36, style: .continuous).fill(Color(hex: "#E9A93F").opacity(0.28)).padding(-8))
                .padding(8)
                .accessibilityLabel(content.imageLabel)

            Text(content.title)
                .font(.egDisplay(28))
                .foregroundStyle(Color.EG.textTitle)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text("\(regionName) 전용 · \(plant.name)")
                .font(.egBody(13, .bold))
                .foregroundStyle(Color.EG.textTitle)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color(hex: content.isResting ? "#FFF1C9" : "#F6C9C4")))

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    ForEach(0..<content.maxStage, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(hex: index < content.fromStage ? "#5FA640" : index < content.stage ? "#E9A93F" : "#F1E8DB"))
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.EG.outline, lineWidth: 2))
                            .frame(height: 14)
                    }
                }
                .frame(width: CGFloat(content.maxStage) * 52)
                Text(content.stageText)
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.textBody)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.stageText)

            Text(content.body)
                .font(.egBody(14))
                .foregroundStyle(Color(hex: "#5E4636"))
                .lineSpacing(4)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 6) {
                Button(action: goGarden) {
                    Text(content.primaryTitle)
                        .font(.egDisplay(19))
                        .foregroundStyle(Color.EG.textTitle)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Capsule().fill(Color.EG.buttonPrimary))
                        .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                        .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                HStack(spacing: 4) {
                    Button("도감에서 보기", action: goCollection)
                        .padding(10)
                    Rectangle()
                        .fill(Color(hex: "#DCCBB8"))
                        .frame(width: 1.5, height: 14)
                        .accessibilityHidden(true)
                    Button("지도로 돌아가기", action: backToMap)
                        .padding(10)
                }
                .font(.egBody(14, .bold))
                .foregroundStyle(Color(hex: "#2F6E55"))
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(EdgeInsets(top: 22, leading: 22, bottom: 12, trailing: 22))
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.EG.surface)
                .shadow(color: Color(hex: "#281C14").opacity(0.18), radius: 10, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 3))
    }
}

// MARK: - 종류별 문구

private struct RewardContent {
    let title: String
    let body: String
    let imageName: String
    let imageLabel: String
    let stageText: String
    let primaryTitle: String
    /// 이미 차 있던 칸 (초록)
    let fromStage: Int
    /// 지금 단계까지 (새로 찬 칸은 노랑)
    let stage: Int
    let maxStage: Int
    /// 쿨다운 — 태그를 노랑으로
    let isResting: Bool

    init(result: RegionVisitResult, reward: VisitReward, plant: GardenObject, region: String) {
        let name = plant.name
        let maxStage = plant.maxStage
        let stage = reward.currentStage ?? 1
        self.maxStage = maxStage
        self.stage = stage
        imageName = GardenArt.imageName(for: name, stage: stage)
        primaryTitle = result.rewardStatus == .unlocked ? "정원에서 보기" : "정원 보러 가기"

        switch result.rewardStatus {
        case .unlocked:
            title = "새 식물을 얻었어요!"
            fromStage = 0
            stageText = "\(stage)단계 / \(maxStage) · 새싹"
            body = "정원에 자동으로 심었어요. \(region.withObjectParticle) 다시 방문하면 \(name.withDirectionParticle) 자라요."
            imageLabel = "\(name) 새싹"
            isResting = false
        case .grown:
            let previous = reward.previousStage ?? max(stage - 1, 0)
            title = "\(name.withSubjectParticle) 자랐어요!"
            fromStage = previous
            stageText = "\(previous)단계 → \(stage)단계"
            if stage >= maxStage {
                body = "다 자랐어요! 이제 더 자라지 않아요. 방문 기록은 지도에 계속 남아요."
            } else {
                let next = Calendar.current.date(byAdding: .day, value: 7, to: result.verifiedAt) ?? result.verifiedAt
                body = "다음 성장은 7일 뒤(\(TravelMapView.monthDay(next)))부터 가능해요."
            }
            imageLabel = "\(stage)단계 \(name)"
            isResting = false
        case .cooldown where reward.nextAvailableAt == nil:
            title = "\(name.withSubjectParticle) 다 자랐어요"
            fromStage = stage
            stageText = "\(stage)단계 / \(maxStage) · 최대"
            body = "이제 더 자라지 않아요. 방문 기록은 지도에 계속 남아요."
            imageLabel = "다 자란 \(name)"
            isResting = false
        case .cooldown, .none:
            title = "인증 완료!"
            fromStage = stage
            stageText = "\(stage)단계 / \(maxStage) · 쉬는 중"
            let next = reward.nextAvailableAt.map { "\(TravelMapView.monthDay($0))부터 다시 키울 수 있어요. " } ?? ""
            body = "같은 지역은 7일에 한 번만 자라요. \(next)방문 기록은 남았어요."
            imageLabel = "쉬는 중인 \(name)"
            isResting = true
        }
    }
}
