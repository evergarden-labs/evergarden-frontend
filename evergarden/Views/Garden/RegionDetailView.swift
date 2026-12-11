//
//  RegionDetailView.swift
//  evergarden
//
//  여행 지도 → 지역 상세 (MAP-03)
//  - 위: 뒤로 · 지역 이름 · 인증 n회 · 마지막 인증일
//  - 이 지역 식물 카드: 가졌으면 그림 · 단계 막대 · 다음에 자랄 날(다 자랐으면 그렇다고),
//    아직이면 실루엣 '?' · '○○에서 방문 인증을 하면 정원에 심어져요', 식물이 없는 지역이면 그 안내
//  - 둘러볼 곳: 분류 칩(전체 · 관광지 · 음식점 · 숙박 …, 처음엔 관광지)은 내려도 위에 붙어 있고,
//    장소 한 줄을 누르면 장소 상세, 아래로 내리면 다음 쪽
//  - '+ 추가' · 장소 상세 '일정에 담기' → 여행 · 날짜를 골라 담는 시트(AddToTripSheet)
//
import SwiftUI

struct RegionDetailView: View {
    @State private var model: RegionDetailModel
    @State private var openedPlace: PlaceSummary?
    /// '+ 추가' → 일정에 담기 시트
    @State private var addingPlace: PlaceSummary?
    @State private var toast: EGToast?
    @Environment(\.dismiss) private var dismiss
    private var catalog: RegionCatalog { .shared }

    init(region: RegionSummary, lastVisitedAt: Date? = nil) {
        _model = State(initialValue: RegionDetailModel(region: region, lastVisitedAt: lastVisitedAt))
    }

    private var title: String {
        model.region.level == .sido ? RegionCatalog.shortName(model.region.name) : model.region.name
    }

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
                content
            }
        }
        .egPixelBackground(.map)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task {
            async let names: Void = catalog.loadIfNeeded()
            await model.load()
            await names
        }
        .navigationDestination(item: $openedPlace) { place in
            PlaceDetailView(placeId: place.placeId, summary: place, allowsAddToTrip: true)
        }
        .sheet(item: $addingPlace) { place in
            AddToTripSheet(place: place) { text in toast = EGToast(text) }
        }
        .egToast($toast, bottomInset: 24)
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
            .accessibilityLabel("방문 지역으로 돌아가기")

            Text(title)
                .font(.egDisplay(26))
                .foregroundStyle(Color.EG.textTitle)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if let detail = model.detail {
                visitBadge(detail)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func visitBadge(_ detail: RegionDetail) -> some View {
        let text: String = {
            guard detail.visited else { return "아직 인증 전" }
            let last = model.lastVisitedAt.map { " · \(TravelMapView.monthDay($0))" } ?? ""
            return "인증 \(detail.visitCount)회\(last)"
        }()
        return Text(text)
            .font(.egBody(13, .bold))
            .foregroundStyle(detail.visited ? Color.EG.greenText : Color(hex: "#6B5240"))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(detail.visited ? Color(hex: "#E3F0DC") : Color.EG.surface))
            .overlay(Capsule().strokeBorder(Color(hex: "#E2D3C1"), lineWidth: 1.5))
            .accessibilityLabel(detail.visited
                ? "인증 \(detail.visitCount)회" + (model.lastVisitedAt.map { ", 마지막 \(TravelMapView.monthDay($0))" } ?? "")
                : "아직 인증하지 않았어요")
    }

    // MARK: - 가운데

    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10, pinnedViews: [.sectionHeaders]) {
                plantCard
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                Section {
                    places
                        .padding(.horizontal, 16)
                } header: {
                    categoryChips
                }
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: - 이 지역 식물

    @ViewBuilder
    private var plantCard: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        HStack(spacing: 14) {
            plantArt
                .frame(width: 72, height: 72)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(hex: model.owned != nil ? "#8CC47E" : "#EADCCB")))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("이 지역 식물")
                    .font(.egBody(12, .bold))
                    .foregroundStyle(Color.EG.textSecondary)
                Text(plantTitle)
                    .font(.egDisplay(19))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let owned = model.owned {
                    stageDots(owned.stage, max: owned.gardenObject.maxStage)
                }
                Text(plantMessage)
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textBody)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(shape.fill(Color(hex: "#FFFAF2")))
        .overlay(shape.strokeBorder(Color.EG.outline, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var plantArt: some View {
        if let owned = model.owned {
            Image(GardenArt.imageName(for: owned.gardenObject.name, stage: owned.stage))
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .padding(8)
        } else if let plant = model.plant {
            ZStack {
                Image(GardenArt.imageName(for: plant.name, stage: GardenArt.drawnStages))
                    .resizable()
                    .renderingMode(.template)
                    .interpolation(.none)
                    .scaledToFit()
                    .foregroundStyle(Color.black.opacity(0.18))
                    .padding(8)
                Text("?")
                    .font(.egDisplay(26))
                    .foregroundStyle(Color(hex: "#8C7360"))
            }
        } else {
            Image("mascot_fairy")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .padding(8)
        }
    }

    private var plantTitle: String {
        if let owned = model.owned { return owned.gardenObject.name }
        if model.plant != nil { return model.gardenKnown ? "아직 못 만난 식물" : "이 지역 전용 식물" }
        return "아직 없어요"
    }

    private var plantMessage: String {
        if let owned = model.owned {
            if owned.isFullyGrown { return "다 자랐어요. 정원에서 가장 크게 피어 있어요." }
            if let next = owned.nextGrowableAt, next > Date() {
                return "\(TravelMapView.monthDay(next))부터 여기서 다시 인증하면 한 단계 자라요."
            }
            return "지금 여기서 인증하면 한 단계 자라요."
        }
        if model.plant != nil {
            return "\(title)에서 방문 인증을 하면 정원에 심어져요."
        }
        return "이 지역에는 아직 심을 식물이 없어요. 방문 인증은 기록으로 남아요."
    }

    private func stageDots(_ stage: Int, max: Int) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<max, id: \.self) { index in
                Capsule()
                    .fill(Color(hex: index < stage ? "#5FA640" : "#E2D3C1"))
                    .frame(height: 6)
            }
        }
        .frame(width: CGFloat(max) * 16)
        .accessibilityLabel("\(stage)단계 / \(max)단계")
    }

    // MARK: - 둘러볼 곳

    private var categoryChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("둘러볼 곳")
                .font(.egDisplay(18))
                .foregroundStyle(Color.EG.textTitle)
                .padding(.horizontal, 16)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PlaceCategory.filters, id: \.title) { filter in
                        let on = model.category == filter.contentTypeId
                        EGChip(filter.title, style: on ? .filterOn : .filterOff) {
                            model.selectCategory(filter.contentTypeId)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.EG.background)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
    }

    @ViewBuilder
    private var places: some View {
        switch model.placesPhase {
        case .loading:
            ProgressView()
                .tint(Color.EG.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        case .failed:
            placesFailure
                .padding(.top, 12)
        case .loaded where model.places.isEmpty:
            Text(model.category.flatMap { PlaceCategory.name(for: $0) }.map { "이 지역에 등록된 \($0.withSubjectParticle) 없어요." }
                 ?? "이 지역에 등록된 장소가 없어요.")
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
        case .loaded:
            Text("\(model.totalCount.formatted())곳 · 한국관광공사 제공")
                .font(.egCaption)
                .foregroundStyle(Color.EG.textSecondary)
                .padding(.horizontal, 2)
                .padding(.top, 4)
            ForEach(model.places) { place in
                PlaceResultRow(place: place,
                               regionName: catalog.displayName(place.region),
                               open: { openedPlace = place },
                               toggle: { addingPlace = place })
                    .task { await model.loadMoreIfNeeded(current: place) }
            }
            if model.isLoadingMore {
                ProgressView()
                    .tint(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
        }
    }

    /// 관광공사 장애(503)와 그 밖의 실패
    private var placesFailure: some View {
        let tourDown = model.placesError?.code == .tourAPIUnavailable
        return VStack(spacing: 10) {
            Text(tourDown ? "관광 정보를 잠깐 불러올 수 없어요" : "장소를 불러오지 못했어요")
                .font(.egDisplay(18))
                .foregroundStyle(Color.EG.errorEmphasis)
                .multilineTextAlignment(.center)
            Text(tourDown ? "한국관광공사 서비스가 응답하지 않아요.\n잠시 후 다시 시도해 주세요." : (model.placesError?.userMessage ?? ""))
                .font(.egCaption)
                .lineSpacing(3)
                .foregroundStyle(Color.EG.textBody)
                .multilineTextAlignment(.center)
            Button("다시 시도") { Task { await model.loadPlaces() } }
                .buttonStyle(.eg(.secondary, size: .small))
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.errorInput))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.errorLine, lineWidth: 2))
    }
}

#Preview {
    NavigationStack {
        RegionDetailView(region: RegionSummary(code: "6", name: "부산광역시", level: .sido))
    }
}
