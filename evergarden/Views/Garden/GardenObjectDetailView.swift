//
//  GardenObjectDetailView.swift
//  evergarden
//
//  식물 상세 (GARDEN-01) — 디자인 캔버스 '식물 상세'
//  - 위: 정원 배경 위에 지금 단계 그림을 크게
//  - 이름 · '부산 전용', 단계 칸(지금 단계는 빨간 테두리, 아직인 단계는 실루엣)
//  - 처음 해금 · 그 지역 인증 기록(GET /users/me/regions) · 마지막 성장 · 다음 성장 가능(쉬는 중이면 막대)
//  - 아래: '정원에서 보기'(정원으로 돌아가 그 식물을 골라 둬요) · '○○ 여행 계획하기'(플래너 탭)
//
import SwiftUI

struct GardenObjectDetailView: View {
    let object: UserGardenObject
    let showInGarden: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.selectTab) private var selectTab
    /// 그 지역 인증 횟수 (받는 중 · 실패면 nil)
    @State private var visitCount: Int?

    private var plant: GardenObject { object.gardenObject }
    private var regionName: String? { plant.region.map { RegionCatalog.shortName($0.name) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 18) {
                    title
                    stages
                    infoList
                }
                .padding(EdgeInsets(top: 22, leading: 20, bottom: 24, trailing: 20))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                        .fill(Color.EG.background)
                )
                .padding(.top, -26)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .top)
        .background(Color.EG.background)
        .overlay(alignment: .topLeading) { backButton }
        .safeAreaInset(edge: .bottom) { buttons }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await loadVisitCount() }
    }

    private func loadVisitCount() async {
        guard let code = plant.region?.code,
              let statuses = try? await APIClient.shared.data(.myRegions()) else { return }
        visitCount = statuses.first { $0.region.code == code }?.visitCount ?? 0
    }

    // MARK: - 위 그림

    private static let heroHeight: CGFloat = 330

    private var hero: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let scale = width / 390
            Image("garden_bg")
                .resizable()
                .interpolation(.none)
                .frame(width: width, height: 844 * scale)
                .offset(y: -150 * scale)
        }
        .frame(height: Self.heroHeight)
        .clipped()
        .overlay(alignment: .bottom) {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .fill(Color(hex: "#2F5A27").opacity(0.35))
                    .frame(width: 130, height: 22)
                    .offset(y: 4)
                Image(GardenArt.imageName(for: plant.name, stage: object.stage))
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(width: 192, height: 192)
            }
            .padding(.bottom, 44)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(object.stage)단계 \(plant.name)")
        }
    }

    private var backButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.EG.textBody)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.EG.surface))
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Circle().fill(Color.EG.outline).offset(y: 3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("뒤로")
        .padding(.leading, 16)
        .padding(.top, 8)
    }

    // MARK: - 이름 · 단계

    private var title: some View {
        HStack(spacing: 10) {
            Text(plant.name)
                .font(.egDisplay(30))
                .foregroundStyle(Color.EG.textTitle)
                .accessibilityAddTraits(.isHeader)
            if let regionName {
                Text("\(regionName) 전용")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color(hex: "#F6C9C4")))
            }
        }
    }

    private var stages: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(1...max(plant.maxStage, 1), id: \.self) { stage in
                stageTile(stage)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func stageTile(_ stage: Int) -> some View {
        let reached = stage <= object.stage
        let current = stage == object.stage
        let label = current ? "\(stage)단계 · 지금" : stage == 1 ? "1단계 · 새싹" : "\(stage)단계"
        return VStack(spacing: 6) {
            Group {
                if reached {
                    Image(GardenArt.imageName(for: plant.name, stage: stage))
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                } else {
                    Image(GardenArt.imageName(for: plant.name, stage: stage))
                        .resizable()
                        .renderingMode(.template)
                        .interpolation(.none)
                        .scaledToFit()
                        .foregroundStyle(Color.black.opacity(0.18))
                }
            }
            .frame(width: 56, height: 56)
            .frame(width: 76, height: 76)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: reached ? "#8CC47E" : "#EADCCB")))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(current ? Color(hex: "#C2554B") : reached ? Color.EG.outline : Color(hex: "#DCCBB8"),
                                  lineWidth: current ? 3 : 2)
            )
            Text(label)
                .font(.egBody(12, .bold))
                .foregroundStyle(current ? Color(hex: "#A0521A") : Color.EG.textSecondary)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reached ? label : "\(stage)단계, 아직이에요")
    }

    // MARK: - 기록

    private var infoList: some View {
        VStack(spacing: 0) {
            row("처음 해금", GardenView.dayText(object.unlockedAt))
            if let regionName {
                divider
                row("\(regionName) 인증 기록", visitCount.map { "\($0)회" } ?? "—")
            }
            divider
            row("마지막 성장", object.lastGrownAt.map { GardenView.dayText($0) } ?? "아직 없어요")
            divider
            nextGrowth
        }
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    private var divider: some View {
        Rectangle()
            .fill(Color(hex: "#E2D3C1"))
            .frame(height: 1)
    }

    private func row(_ label: String, _ value: String, valueColor: Color = Color.EG.textTitle) -> some View {
        HStack {
            Text(label)
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.egBody(14, .bold))
                .foregroundStyle(valueColor)
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var nextGrowth: some View {
        if let next = object.nextGrowableAt {
            let now = Date()
            if next > now {
                let total = TimeInterval(UserGardenObject.cooldownDays * 86_400)
                let progress = min(max(1 - next.timeIntervalSince(now) / total, 0), 1)
                let daysLeft = max(Int((next.timeIntervalSince(now) / 86_400).rounded(.up)), 1)
                VStack(spacing: 0) {
                    row("다음 성장 가능", "\(TravelMapView.monthDay(next))부터 · \(daysLeft)일 남음",
                        valueColor: Color(hex: "#A0521A"))
                    GeometryReader { proxy in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(hex: "#F1E8DB"))
                            Capsule().fill(Color(hex: "#E9A93F"))
                                .frame(width: proxy.size.width * progress)
                        }
                    }
                    .frame(height: 8)
                    .padding(.bottom, 14)
                    .accessibilityHidden(true)
                }
            } else {
                row("다음 성장 가능", "지금 인증하면 자라요", valueColor: Color.EG.greenText)
            }
        } else {
            row("다음 성장 가능", "다 자랐어요", valueColor: Color.EG.greenText)
        }
    }

    // MARK: - 아래 버튼

    private var buttons: some View {
        HStack(spacing: 10) {
            Button(action: showInGarden) {
                Text("정원에서 보기")
                    .font(.egDisplay(17))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule().fill(Color.EG.surface))
                    .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            Button { selectTab(.planner) } label: {
                Text(regionName.map { "\($0) 여행 계획하기" } ?? "여행 계획하기")
                    .font(.egDisplay(17))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule().fill(Color.EG.buttonPrimary))
                    .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
    }
}
