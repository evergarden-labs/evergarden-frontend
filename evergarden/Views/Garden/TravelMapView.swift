//
//  TravelMapView.swift
//  evergarden
//
//  정원 → 여행 지도 (MAP-01 · 02 · 03) — 디자인 캔버스 '여행 지도와 지역 인증'
//  - 위: 뒤로 · '여행 지도' · 방문 n / 16 시·도
//  - 16개 시/도 칸: 다녀온 곳은 초록 + 새싹, 안 간 곳은 점선. 고른 칸은 빨간 테두리
//  - 아래 판: 고른 지역 이름 · 인증 횟수 · 마지막 인증일 · 관광지 몇 곳(누르면 장소 상세)
//    '자세히 보기' → 지역 상세(RegionDetailView: 이 지역 식물 · 분류별 장소 전체)
//  - '여기서 방문 인증' → 결과 카드(해금 · 성장 · 쿨다운 · 실패) → '정원 보러 가기' / '다시 시도' / '설정 열기'
//    식물이 생기거나 자랐거나 쉬는 중이면 보상 화면(GardenRewardView)을 먼저 크게 띄워요
//
import SwiftUI

struct TravelMapView: View {
    /// 보상 화면 '도감에서 보기' — 지도를 닫고 도감으로
    var showCollection: () -> Void = {}

    @State private var model = TravelMapModel()
    @State private var openedPlace: PlaceSummary?
    /// '자세히 보기' → 지역 상세
    @State private var openedRegion: RegionSummary?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            header
            switch model.phase {
            case .loading:
                EGLoadingView()
                    .frame(maxHeight: .infinity)
            case .failed:
                if let error = model.error {
                    EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
                        .padding(20)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
                        .padding(16)
                        .frame(maxHeight: .infinity)
                }
            case .loaded:
                board
                    .padding(.top, 20)
                Spacer(minLength: 16)
                panel
            }
        }
        .background {
            Image("map_sky_tile")
                .resizable(resizingMode: .tile)
                .interpolation(.none)
                .background(Color(hex: "#8FC4EC"))
                .ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await model.load() }
        .navigationDestination(item: $openedPlace) { place in
            PlaceDetailView(placeId: place.placeId, summary: place, allowsAddToTrip: true)
        }
        .navigationDestination(item: $openedRegion) { region in
            RegionDetailView(region: region,
                             lastVisitedAt: model.statuses.first { $0.region.code == region.code }?.lastVisitedAt)
        }
        .fullScreenCover(isPresented: rewardShown, onDismiss: {
            switch afterReward {
            case .garden: dismiss()
            case .collection: showCollection()
            case nil: break
            }
            afterReward = nil
        }) {
            if let result = model.presentedReward {
                GardenRewardView(result: result,
                                 regionName: rewardRegionName(result),
                                 goGarden: {
                                     afterReward = .garden
                                     model.presentedReward = nil
                                 },
                                 goCollection: {
                                     afterReward = .collection
                                     model.presentedReward = nil
                                 },
                                 backToMap: { model.presentedReward = nil })
            }
        }
    }

    /// 보상 화면을 닫은 뒤 갈 곳 (nil = 지도에 남기)
    @State private var afterReward: AfterReward?

    private enum AfterReward {
        case garden
        case collection
    }

    private var rewardShown: Binding<Bool> {
        Binding(get: { model.presentedReward != nil },
                set: { if !$0 { model.presentedReward = nil } })
    }

    /// 보상은 시/도 전용 식물이라 시/도 줄임말로
    private func rewardRegionName(_ result: RegionVisitResult) -> String {
        if let region = result.reward?.gardenObject?.region { return RegionCatalog.shortName(region.name) }
        if let sido = model.sidoCode(of: result.region),
           let status = model.statuses.first(where: { $0.region.code == sido }) {
            return RegionCatalog.shortName(status.region.name)
        }
        return result.region.name
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 8) {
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
            .accessibilityLabel("정원으로 돌아가기")

            Text("여행 지도")
                .font(.egDisplay(26))
                .foregroundStyle(Color(hex: "#1F3A55"))
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if model.phase == .loaded {
                Text("방문 \(model.visitedCount) / \(model.statuses.count) 시·도")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.EG.surface))
                    .overlay(Capsule().strokeBorder(Color(hex: "#E2D3C1"), lineWidth: 1.5))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    // MARK: - 지도 칸

    private var board: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
            ForEach(TravelMapModel.layout, id: \.self) { name in
                tile(name)
            }
        }
        .padding(7)
        .frame(width: 304)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: "#5FA640")))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(hex: "#2F5A27"), lineWidth: 3))
    }

    @ViewBuilder
    private func tile(_ name: String) -> some View {
        let status = model.status(forTile: name)
        let visited = status?.visited ?? false
        let selected = status != nil && status?.region.code == model.selectedCode
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button { model.select(status?.region.code) } label: {
            VStack(spacing: 2) {
                if visited {
                    SproutMark()
                        .fill(Color(hex: "#2F5A27"))
                        .frame(width: 16, height: 16)
                }
                Text(name)
                    .font(.egDisplay(15))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color(hex: visited ? "#22331C" : "#6B5240"))
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(shape.fill(Color(hex: visited ? "#CFE8B8" : "#F3EADD")))
            .overlay {
                if selected {
                    shape.strokeBorder(Color(hex: "#C2554B"), lineWidth: 4)
                } else if visited {
                    shape.strokeBorder(Color(hex: "#2F5A27"), lineWidth: 2)
                } else {
                    shape.strokeBorder(Color(hex: "#A88E76"), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(status == nil || model.isVerifying)
        .accessibilityLabel("\(name), \(visited ? "방문함" : "아직 방문 안 함")")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - 아래 판

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch model.verify {
            case .done(let outcome):
                resultCard(outcome)
            case .idle, .verifying:
                if let selected = model.selected { regionInfo(selected) }
            }
            Spacer(minLength: 0)
            actionButton
        }
        .padding(EdgeInsets(top: 18, leading: 20, bottom: 12, trailing: 20))
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
        .background(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                .fill(Color(hex: "#FBF4E8"))
                .overlay(alignment: .top) {
                    UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28, style: .continuous)
                        .stroke(Color.EG.outline, lineWidth: 3)
                }
                .ignoresSafeArea(edges: .bottom)
        }
        .animation(.easeOut(duration: 0.2), value: model.selectedCode)
    }

    private func regionInfo(_ status: RegionVisitStatus) -> some View {
        let code = status.region.code
        let places = model.places[code]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(RegionCatalog.shortName(status.region.name))
                    .font(.egDisplay(26))
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(visitText(status))
                    .font(.egBody(13))
                    .foregroundStyle(Color(hex: "#6B5240"))
            }
            HStack {
                Text("이 지역 둘러보기")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.textBody)
                Spacer(minLength: 8)
                Button { openedRegion = status.region } label: {
                    HStack(spacing: 2) {
                        Text("자세히 보기")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .heavy))
                    }
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.greenText)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(model.isVerifying)
                .accessibilityLabel("\(RegionCatalog.shortName(status.region.name)) 자세히 보기")
            }
            if let places, !places.isEmpty {
                EGFlowRow(spacing: 6) {
                    ForEach(places) { place in
                        Button { openedPlace = place } label: {
                            Text(place.title)
                                .font(.egBody(13, .bold))
                                .foregroundStyle(Color.EG.textBody)
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .frame(height: 36)
                                .background(Capsule().fill(Color.EG.surface))
                                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                                .background(Capsule().fill(Color.EG.outline).offset(y: 3))
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 3)
                    }
                }
            } else if places == nil, model.loadingPlaces.contains(code) {
                ProgressView().tint(Color.EG.textSecondary)
                    .frame(height: 39)
            } else {
                Text("아직 둘러볼 장소를 불러오지 못했어요.")
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textSecondary)
                    .frame(height: 39)
            }
        }
    }

    private func visitText(_ status: RegionVisitStatus) -> String {
        guard status.visited else { return "아직 인증하지 않았어요" }
        let last = status.lastVisitedAt.map { " · 마지막 \(Self.monthDay($0))" } ?? ""
        return "인증 \(status.visitCount)회\(last)"
    }

    // MARK: - 결과 카드

    private func resultCard(_ outcome: TravelMapModel.Outcome) -> some View {
        let content = ResultContent(outcome, model: model)
        return HStack(alignment: .top, spacing: 14) {
            content.art
                .frame(width: 64, height: 80)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.EG.surface.opacity(0.7)))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(content.title)
                    .font(.egDisplay(20))
                    .foregroundStyle(Color.EG.textBody)
                Text(content.body)
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(content.background))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: - 아래 버튼

    private var actionButton: some View {
        let (label, color, action): (String, Color, () -> Void) = {
            switch model.verify {
            case .idle:
                return ("여기서 방문 인증", Color.EG.buttonPrimary, { Task { await model.verifyHere() } })
            case .verifying:
                return ("위치 확인하는 중…", Color.EG.buttonPrimary, {})
            case .done(let outcome) where outcome.isSuccess:
                return ("정원 보러 가기", Color(hex: "#8CC47E"), { dismiss() })
            case .done(.permissionDenied):
                return ("설정 열기", Color.EG.buttonPrimary, {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                })
            case .done:
                return ("다시 시도", Color.EG.buttonPrimary, { Task { await model.verifyHere() } })
            }
        }()
        return Button(action: action) {
            HStack(spacing: 8) {
                if model.isVerifying {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Image(systemName: "scope")
                        .font(.system(size: 18, weight: .bold))
                }
                Text(label)
                    .font(.egDisplay(20))
            }
            .foregroundStyle(Color.EG.textTitle)
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .background(Capsule().fill(color))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: 4))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.isVerifying || model.selected == nil)
        .padding(.bottom, 4)
    }

    // MARK: - 날짜

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "MM.dd"
        return formatter
    }()

    static func monthDay(_ date: Date) -> String { monthDayFormatter.string(from: date) }
}

// MARK: - 결과 문구

private struct ResultContent {
    let title: String
    let body: String
    let background: Color
    let art: AnyView

    @MainActor
    init(_ outcome: TravelMapModel.Outcome, model: TravelMapModel) {
        let failColor = Color(hex: "#F6E0DC")
        let fairy = AnyView(Image("mascot_fairy").resizable().interpolation(.none).scaledToFit().padding(4))
        switch outcome {
        case .reward(let result):
            let region = Self.regionName(result.region, model: model)
            let plant = result.reward?.gardenObject
            let art: AnyView = plant.map { plant in
                let stage = result.reward?.currentStage ?? 1
                return AnyView(Image(GardenArt.imageName(for: plant.name, stage: stage))
                    .resizable().interpolation(.none).scaledToFit().padding(4))
            } ?? fairy
            switch result.rewardStatus {
            case .unlocked:
                title = "새 식물 해금!"
                let name = plant?.name ?? "\(region) 전용 식물"
                // 따옴표 뒤에 조사만 붙여요: ‘동백꽃’이 · ‘양배추’가
                body = "\(region) 인증 완료. ‘\(name)’\(name.withSubjectParticle.suffix(1)) 정원에 심어졌어요."
                background = Color.EG.greenTint
            case .grown:
                let name = plant?.name ?? "식물"
                let from = result.reward?.previousStage.map { "\($0)단계 → " } ?? ""
                let to = result.reward?.currentStage.map { "\($0)단계로" } ?? "한 단계"
                title = "식물이 자랐어요"
                body = "\(region) 인증 완료. \(name.withSubjectParticle) \(from)\(to) 자랐어요."
                background = Color.EG.greenTint
            case .cooldown:
                title = "인증은 완료됐어요"
                if let next = result.reward?.nextAvailableAt {
                    body = "같은 지역은 7일에 한 번만 자라요. \(TravelMapView.monthDay(next))부터 다시 키울 수 있어요."
                } else {
                    let name = plant?.name ?? "이 지역 식물"
                    body = "\(name.withSubjectParticle) 이미 다 자랐어요. \(region) 방문 기록은 남겨 뒀어요."
                }
                background = Color(hex: "#FFF1C9")
            case .none:
                title = "인증은 완료됐어요"
                body = "\(region) 방문을 기록했어요. 이 지역에는 아직 심을 식물이 없어요."
                background = Color(hex: "#FFF1C9")
            }
            self.art = art
        case .lowAccuracy:
            title = "위치가 정확하지 않아요"
            body = "현재 정확도가 100m보다 넓어요. 실내나 지하라면 밖으로 나와서 다시 시도해 주세요. ‘정확한 위치’가 꺼져 있다면 설정에서 켜 주세요."
            background = failColor
            art = fairy
        case .permissionDenied:
            title = "위치 권한이 필요해요"
            body = "설정에서 위치 권한을 ‘앱을 사용하는 동안’으로 바꿔주세요."
            background = failColor
            art = fairy
        case .locationUnavailable:
            title = "위치를 받지 못했어요"
            body = "신호가 약한 곳일 수 있어요. 잠시 뒤 다시 시도해 주세요."
            background = failColor
            art = fairy
        case .regionNotDetermined:
            title = "지역을 확인하지 못했어요"
            body = "지금 계신 곳 근처에서 지역을 찾지 못했어요. 관광지나 시내 가까이에서 다시 시도해 주세요."
            background = failColor
            art = fairy
        case .failed(let error):
            title = "인증하지 못했어요"
            body = error.userMessage
            background = failColor
            art = fairy
        }
    }

    /// 시/도는 줄임말, 시군구는 "부산 해운대구"
    @MainActor
    private static func regionName(_ region: RegionSummary, model: TravelMapModel) -> String {
        if region.level == .sido { return RegionCatalog.shortName(region.name) }
        guard let sido = model.sidoCode(of: region),
              let status = model.statuses.first(where: { $0.region.code == sido }) else { return region.name }
        return "\(RegionCatalog.shortName(status.region.name)) \(region.name)"
    }
}

// MARK: - 새싹 표시 (디자인의 16px 픽셀 새싹)

private struct SproutMark: Shape {
    /// 16칸 기준 꼭짓점 — 줄기 · 왼쪽 잎 · 오른쪽 잎
    private static let polygons: [[(CGFloat, CGFloat)]] = [
        [(7, 15), (7, 8), (8, 8), (8, 15)],
        [(2, 6), (4, 6), (4, 5), (6, 5), (6, 6), (7, 6), (7, 8), (5, 8), (5, 7), (3, 7), (3, 6), (2, 6)],
        [(9, 5), (10, 5), (10, 4), (13, 4), (13, 5), (14, 5), (14, 6), (13, 6), (13, 7), (11, 7), (11, 8), (9, 8)],
    ]

    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 16
        var path = Path()
        for polygon in Self.polygons {
            path.addLines(polygon.map { CGPoint(x: rect.minX + $0.0 * unit, y: rect.minY + $0.1 * unit) })
            path.closeSubpath()
        }
        return path
    }
}
