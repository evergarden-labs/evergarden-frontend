//
//  NearbyPlacesView.swift
//  evergarden
//
//  주변 5km 추천 · PLAN-08 — 디자인 캔버스 '3 플래너 › NearbyPlaces'
//  - 위: 그날 장소(분홍 번호) · 각 장소 반경 5km(초록 점선) · 추천(초록 점) · 고른 곳은 가장 가까운 장소와 이음
//  - 아래 시트: 분류 칩 · 추천 목록(가장 가까운 그날 장소에서 몇 km) · 'N곳 N일차에 추가'
//
//  시안과 다른 점: 시안은 "어느 장소 주변을 볼까요?"로 기준 장소 하나를 고르지만,
//  서버는 그날 장소 전부를 기준으로 가까운 순서만 줘서 기준 고르기는 뺐어요.
//  대신 줄마다 가장 가까운 장소를 보여줘요.
//
import MapKit
import SwiftUI

struct NearbyPlacesView: View {
    /// 담은 수 (0이면 안 담음)
    var onAdded: (Int) -> Void = { _ in }

    @State private var model: NearbyPlacesModel
    @State private var toast: EGToast?
    @State private var openedPlace: PlaceSummary?
    @Environment(\.dismiss) private var dismiss

    init(model: NearbyPlacesModel, onAdded: @escaping (Int) -> Void = { _ in }) {
        _model = State(initialValue: model)
        self.onAdded = onAdded
    }

    var body: some View {
        // 시트는 손잡이 · 제목을 끌어 지도 위로 펼치거나 내릴 수 있어요 (ResizableMapSheet)
        ResizableMapSheet(
            defaultTop: 300,
            minTop: 56,
            // 접어도 제목 · 분류 · '추가' 버튼은 남아요 (목록만 줄어요)
            minSheetHeight: 250,
            map: { coveredBottom in
                NearbyMap(stops: model.stops, recommended: Array(model.visible.prefix(NearbyMap.maxDots)),
                          selected: model.selected, nearest: model.nearestStop(to:), bottomInset: coveredBottom + 10)
            },
            overlay: { EmptyView() },
            sheet: { handle in sheet(handle: handle) }
        )
        .background(Color.EG.background)
        .overlay(alignment: .topLeading) { topBar }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 110)
        .navigationDestination(item: $openedPlace) { place in
            PlaceDetailView(placeId: place.placeId, summary: place)
        }
        .onChange(of: model.message) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.message = nil
        }
        .task { if model.items.isEmpty { await model.load() } }
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("일정으로 돌아가기")

            legend
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var legend: some View {
        HStack(spacing: 8) {
            Circle().fill(Color.EG.buttonPrimary).overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                .frame(width: 12, height: 12)
            Text("내 일정")
            Circle().fill(Color.EG.buttonConfirm).overlay(Circle().strokeBorder(Color.EG.greenText, lineWidth: 2))
                .frame(width: 10, height: 10)
            Text("추천")
            Path { path in
                path.move(to: CGPoint(x: 0, y: 1))
                path.addLine(to: CGPoint(x: 16, y: 1))
            }
            .stroke(Color.EG.green, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            .frame(width: 16, height: 2)
            Text("반경 5km")
        }
        .font(.egBody(12, .bold, relativeTo: .caption))
        .foregroundStyle(Color.EG.textBody)
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(Capsule().fill(Color.EG.surface.opacity(0.94)))
        .overlay(Capsule().strokeBorder(Color.EG.lineSoft, lineWidth: 1.5))
        .accessibilityHidden(true)
    }

    // MARK: - 아래 시트

    private func sheet(handle: SheetDragHandle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                // 제목 줄을 끌어 시트 높이를 바꿔요
                HStack(alignment: .firstTextBaseline) {
                    Text("주변 추천 장소")
                        .font(.egDisplay(24, relativeTo: .title2))
                        .foregroundStyle(Color.EG.textBody)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text("\(model.day.dayNumber)일차 \(model.day.date.monthDay) · 반경 5km")
                        .font(.egCaptionSmall)
                        .foregroundStyle(Color.EG.textSecondary)
                }
                .padding(.horizontal, 16)
                .sheetDragHandle(handle)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(PlaceCategory.filters, id: \.title) { filter in
                            EGChip(filter.title, style: model.category == filter.contentTypeId ? .filterOn : .filterOff) {
                                model.category = filter.contentTypeId
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
                }
            }
            .padding(.top, 16)

            content
                .frame(maxHeight: .infinity, alignment: .top)

            bottomBar
        }
        .plannerMapSheet()
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .tint(Color.EG.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 160)
        case .failed:
            if let error = model.error {
                VStack(alignment: .leading, spacing: 10) {
                    EGBanner(.error, title: "주변 장소를 불러오지 못했어요", error.userMessage)
                    Button("다시 시도") { Task { await model.load() } }
                        .buttonStyle(.eg(.secondary, size: .small))
                }
                .padding(.horizontal, 16)
            }
        case .loaded:
            if model.visible.isEmpty && !model.isLoadingMore {
                EGEmptyStateView(title: model.category == nil ? "주변 5km에 추천할 곳이 없어요" : "이 분류는 주변에 없어요",
                                 message: model.category == nil
                                     ? "이미 담은 곳은 빼고 보여 드려요."
                                     : "다른 분류를 골라 보세요.")
                    .frame(maxWidth: .infinity)
            } else {
                list
            }
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(Array(model.visible.enumerated()), id: \.element.id) { index, place in
                    NearbyRow(number: index + 1, place: place, nearest: model.nearestStop(to: place),
                              selected: model.isSelected(place),
                              open: { openedPlace = place },
                              toggle: { model.toggle(place) })
                        .task { await model.loadMoreIfNeeded(current: place) }
                }
                if model.isLoadingMore {
                    ProgressView()
                        .tint(Color.EG.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                Text("한국관광공사 제공 · 이미 담은 곳은 빼고 가까운 순")
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.textPlaceholder)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
    }

    private var bottomBar: some View {
        let count = model.selected.count
        let day = model.day.dayNumber
        return VStack(spacing: 6) {
            Text(count > 0 ? "\(day)일차 끝에 추가돼요. 순서는 AI 순서 정리로 맞출 수 있어요."
                           : "추가할 장소를 골라 주세요")
                .font(.egCaptionSmall)
                .foregroundStyle(Color.EG.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await addSelected() }
            } label: {
                if model.isAdding {
                    ProgressView().tint(Color.EG.onButtonConfirm)
                } else {
                    Text(count > 0 ? "\(count)곳 \(day)일차에 추가" : "추가할 장소 없음")
                }
            }
            .buttonStyle(.eg(.confirm, size: .large, fullWidth: true))
            .disabled(count == 0 || model.isAdding)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
    }

    private func addSelected() async {
        let wanted = model.selected.count
        let added = await model.addSelected()
        guard added > 0 else { return }
        onAdded(added)
        // 다 담았으면 일정으로 돌아감 (일부만 담았으면 남은 것을 다시 시도할 수 있게 머묾)
        if added == wanted { dismiss() }
    }
}

// MARK: - 추천 한 줄

private struct NearbyRow: View {
    let number: Int
    let place: PlaceSummary
    let nearest: (number: Int, title: String, meters: Double)?
    let selected: Bool
    let open: () -> Void
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: open) {
                HStack(spacing: 10) {
                    Text("\(number)")
                        .font(.egDisplay(13, relativeTo: .caption))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(selected ? Color.EG.green : Color.EG.buttonConfirm))
                        .overlay(Circle().strokeBorder(Color.EG.greenText, lineWidth: 2))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.title)
                            .font(.egBody(14, .bold))
                            .foregroundStyle(Color.EG.textTitle)
                            .lineLimit(1)
                        detail
                            .font(.egCaptionSmall)
                            .foregroundStyle(Color.EG.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("장소 정보 보기")

            Button(action: toggle) {
                Text(selected ? "✓ 담음" : "+ 추가").frame(minWidth: 52)
            }
            .buttonStyle(.eg(selected ? .secondary : .confirm, size: .small))
            .accessibilityLabel(selected ? "\(place.title) 고르기 취소" : "\(place.title) 고르기")
        }
        .padding(.vertical, 8)
        .padding(.leading, 10)
        .padding(.trailing, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(selected ? Color.EG.buttonConfirm : Color.EG.lineSoft, lineWidth: 2))
    }

    private var detail: Text {
        let category = PlaceCategory.name(for: place.contentTypeId).map { "\($0) · " } ?? ""
        guard let nearest else { return Text(category) }
        let distance = Text(GeoDistance.text(meters: nearest.meters)).bold().foregroundStyle(Color.EG.greenText)
        return Text("\(category)\(nearest.number)번 \(nearest.title)에서 \(distance)")
    }
}

// MARK: - 지도

private struct NearbyMap: View {
    let stops: [PlaceSummary]
    let recommended: [PlaceSummary]
    let selected: [PlaceSummary]
    let nearest: (PlaceSummary) -> (number: Int, title: String, meters: Double)?
    /// 아래 시트가 가리는 높이 — 그 위에 지도를 맞춰요
    var bottomInset: CGFloat = 80

    /// 점이 너무 많으면 지도가 덮여서 목록 앞쪽만
    static let maxDots = 15
    static let radius = 5_000.0

    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            ForEach(Array(stops.enumerated()), id: \.offset) { _, stop in
                MapCircle(center: stop.coordinate, radius: Self.radius)
                    .foregroundStyle(Color.EG.buttonConfirm.opacity(0.10))
                    .stroke(Color.EG.green, style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
            }
            if stops.count >= 2 {
                MapPolyline(coordinates: stops.map(\.coordinate))
                    .stroke(Color.EG.errorLine.opacity(0.7), lineWidth: 3)
            }
            ForEach(selected) { place in
                if let near = nearest(place) {
                    MapPolyline(coordinates: [stops[near.number - 1].coordinate, place.coordinate])
                        .stroke(Color.EG.green, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [6, 5]))
                }
            }
            ForEach(Array(recommended.enumerated()), id: \.element.id) { index, place in
                let on = selected.contains { $0.placeId == place.placeId }
                Annotation(place.title, coordinate: place.coordinate, anchor: .center) {
                    Text("\(index + 1)")
                        .font(.egDisplay(on ? 12 : 10, relativeTo: .caption2))
                        .foregroundStyle(.white)
                        .frame(width: on ? 24 : 18, height: on ? 24 : 18)
                        .background(Circle().fill(on ? Color.EG.green : Color.EG.buttonConfirm))
                        .overlay(Circle().strokeBorder(Color.EG.greenText, lineWidth: 2))
                }
                .annotationTitles(.hidden)
            }
            ForEach(Array(stops.enumerated()), id: \.offset) { index, stop in
                Annotation(stop.title, coordinate: stop.coordinate, anchor: .center) {
                    CoursePin(number: index + 1, size: 28)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { }
        .safeAreaPadding(.top, 110)
        .safeAreaPadding(.bottom, bottomInset)
        .onAppear { reposition() }
        .accessibilityLabel("주변 5km 추천 장소 \(recommended.count)곳 지도")
    }

    /// 그날 장소들의 5km 원이 다 보이게
    private func reposition() {
        let rects = stops.map { MKCircle(center: $0.coordinate, radius: Self.radius).boundingMapRect }
        guard let first = rects.first else { return }
        position = .rect(rects.dropFirst().reduce(first) { $0.union($1) })
    }
}

#Preview("주변 추천") {
    let _ = EGFont.registerAll()
    let gu = RegionSummary(code: "26350", name: "해운대구", level: .sigungu)
    let day = TripDay(dayNumber: 1, date: DateOnly(year: 2026, month: 12, day: 19), places: [
        TripPlace(tripPlaceId: 1, place: PlaceSummary(placeId: 1, contentId: nil, contentTypeId: "12", title: "해운대해수욕장",
                                                      thumbnailUrl: nil, lat: 35.1587, lng: 129.1604, region: gu),
                  dayNumber: 1, sortOrder: 1, memo: nil),
    ])
    return NavigationStack {
        NearbyPlacesView(model: NearbyPlacesModel(tripId: 1, day: day))
    }
}
