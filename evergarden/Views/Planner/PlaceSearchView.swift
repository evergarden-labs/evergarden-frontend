//
//  PlaceSearchView.swift
//  evergarden
//
//  장소 검색 · PLAN-06 / PLAN-02 — 디자인 캔버스 '3 플래너 › PlaceSearch'
//  - 위: 검색칸 · 지역 고르기 · 분류 칩
//  - 가운데: 검색 결과(+ 추가 / ✓ 담음) · 검색 전엔 최근 검색과 이 일정의 여행지 · 결과 없음 · 관광공사 장애
//  - 아래: 담을 날 고르기 · 'N곳 담고 일정으로'
//
import SwiftUI

struct PlaceSearchView: View {
    /// 화면을 떠날 때 (담거나 뺀 게 있으면 true)
    var onFinish: (Bool) -> Void = { _ in }

    @State private var model: PlaceSearchModel
    @State private var toast: EGToast?
    @State private var openedPlace: PlaceSummary?
    @Environment(\.dismiss) private var dismiss
    private var catalog: RegionCatalog { .shared }

    init(model: PlaceSearchModel, onFinish: @escaping (Bool) -> Void = { _ in }) {
        _model = State(initialValue: model)
        self.onFinish = onFinish
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Color.EG.lineSoft).frame(height: 2)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            bottomBar
        }
        .egPixelBackground(.planner)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 100)
        .navigationDestination(item: $openedPlace) { place in
            PlaceDetailView(placeId: place.placeId, summary: place, picker: model)
        }
        // 조건이 바뀌면 잠깐 기다렸다가 검색 (타자 칠 때마다 부르지 않게)
        .task(id: model.query) {
            if model.query.keyword.isEmpty {
                await model.search()
            } else {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                await model.search()
            }
        }
        .task {
            await catalog.loadIfNeeded()
            await model.loadRegionCounts()
        }
        .onChange(of: model.message) { _, message in
            // 장소 상세가 위에 떠 있으면 그쪽이 보여줌
            guard let message, openedPlace == nil else { return }
            toast = EGToast(message)
            model.message = nil
        }
        .onDisappear {
            // 장소 상세로 들어갈 때는 아직 떠난 게 아님
            if openedPlace == nil { onFinish(model.didChange) }
        }
    }

    // MARK: - 위: 검색칸 · 거르기

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(Color.EG.textBody)
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("일정으로 돌아가기")

                EGSearchField(text: $model.keyword, placeholder: "장소 이름이나 지역으로 찾기") {
                    model.rememberKeyword()
                }
            }
            .padding(.trailing, 16)
            .padding(.leading, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    regionMenu
                    ForEach(PlaceCategory.filters, id: \.title) { filter in
                        let on = model.category == filter.contentTypeId
                        EGChip(filter.title, style: on ? .filterOn : .filterOff) {
                            model.category = filter.contentTypeId
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var regionMenu: some View {
        Menu {
            Button("전체 지역") { model.selectRegion(nil) }
            ForEach(model.trip.regions) { region in
                Button(catalog.displayName(region)) { model.selectRegion(region) }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.system(size: 12, weight: .bold))
                Text(model.region.map { catalog.displayName($0) } ?? "전체 지역")
                    .font(.egBody(13, .bold, relativeTo: .subheadline))
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .heavy))
            }
            .foregroundStyle(Color.EG.greenText)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(Capsule().fill(Color.EG.greenTint))
            .overlay(Capsule().strokeBorder(Color.EG.green, lineWidth: 2))
        }
        .accessibilityLabel("지역: \(model.region.map { catalog.displayName($0) } ?? "전체 지역")")
    }

    // MARK: - 가운데

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            ScrollView { idle.padding(16) }
        case .loading:
            EGLoadingView()
        case .failed:
            ScrollView { failure.padding(16).padding(.top, 44) }
        case .loaded where model.results.isEmpty:
            EGEmptyStateView(title: emptyTitle,
                             message: "띄어쓰기를 바꾸거나 지역을 넓혀서\n다시 찾아보세요.")
        case .loaded:
            results
        }
    }

    private var emptyTitle: String {
        let word = model.query.keyword
        return word.isEmpty ? "이 지역에 등록된 장소가 없어요" : "'\(word)'에 맞는 장소가 없어요"
    }

    private var results: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text(resultTitle)
                    .font(.egCaption)
                    .foregroundStyle(Color.EG.textSecondary)
                    .padding(.horizontal, 2)

                ForEach(model.results) { place in
                    PlaceResultRow(place: place,
                                   regionName: catalog.displayName(place.region),
                                   picked: model.isPicked(place.placeId),
                                   busy: model.pending.contains(place.placeId),
                                   open: { openedPlace = place },
                                   toggle: { Task { await model.toggle(place) } })
                        .task { await model.loadMoreIfNeeded(current: place) }
                }

                if model.isLoadingMore {
                    ProgressView()
                        .tint(Color.EG.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private var resultTitle: String {
        let count = model.totalCount.formatted()
        let word = model.query.keyword
        if word.isEmpty, let region = model.region {
            return "\(catalog.displayName(region)) 장소 \(count)곳 · 한국관광공사 제공"
        }
        return "'\(word)' 검색 결과 \(count)곳 · 한국관광공사 제공"
    }

    /// 검색 전: 최근 검색 · 이 일정의 여행지
    private var idle: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !model.recent.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("최근 검색")
                        .font(.egBody(14, .bold))
                        .foregroundStyle(Color.EG.textBody)
                    EGFlowRow(spacing: 6) {
                        ForEach(model.recent, id: \.self) { word in
                            RecentChip(word: word,
                                       pick: { model.keyword = word },
                                       remove: { model.forget(word) })
                        }
                    }
                }
            }

            if !model.trip.regions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("이 일정의 여행지")
                        .font(.egBody(14, .bold))
                        .foregroundStyle(Color.EG.textBody)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(model.trip.regions) { region in
                            Button { model.browse(region) } label: { regionCard(region) }
                                .buttonStyle(.egCard)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func regionCard(_ region: RegionSummary) -> some View {
        var sub: [String] = []
        if region.level == .sigungu, let parent = catalog.parent(of: region) {
            sub.append(RegionCatalog.shortName(parent.name))
        }
        if let count = model.regionCounts[region.code] {
            sub.append("장소 \(count.formatted())곳")
        }
        return VStack(alignment: .leading, spacing: 2) {
            Text(region.name)
                .font(.egDisplay(18, relativeTo: .headline))
                .foregroundStyle(Color.EG.textBody)
                .lineLimit(1)
            Text(sub.isEmpty ? "둘러보기" : sub.joined(separator: " · "))
                .font(.egCaptionSmall)
                .foregroundStyle(Color.EG.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .egCard(.emphasized, padding: 14, radius: 16)
    }

    /// 관광공사 장애(503)와 그 밖의 실패
    private var failure: some View {
        let tourDown = model.error?.code == .tourAPIUnavailable
        return VStack(spacing: 10) {
            Text(tourDown ? "관광 정보를 잠깐 불러올 수 없어요" : "장소를 불러오지 못했어요")
                .font(.egDisplay(20))
                .foregroundStyle(Color.EG.errorEmphasis)
                .multilineTextAlignment(.center)
            Text(tourDown ? "한국관광공사 서비스가 응답하지 않아요.\n잠시 후 다시 시도해 주세요." : (model.error?.userMessage ?? ""))
                .font(.egCaption)
                .lineSpacing(3)
                .foregroundStyle(Color.EG.textBody)
                .multilineTextAlignment(.center)
            Button("다시 시도") { Task { await model.search() } }
                .buttonStyle(.eg(.secondary, size: .small))
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.errorInput))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.errorLine, lineWidth: 2))
    }

    // MARK: - 아래: 담을 날 · 돌아가기

    private var bottomBar: some View {
        HStack(spacing: 10) {
            TripDayMenu(days: model.trip.days, selection: $model.selectedDay)

            let count = model.addedHere.count
            Button(count > 0 ? "\(count)곳 담고 일정으로" : "일정으로 돌아가기") { dismiss() }
                .buttonStyle(.eg(count > 0 ? .confirm : .secondary, size: .large, fullWidth: true))
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
    }
}

// MARK: - 결과 한 줄

/// 장소 한 줄 — 장소 검색 · 지역 상세에서 같이 써요. `toggle`이 없으면 '+ 추가' 버튼을 숨겨요
struct PlaceResultRow: View {
    let place: PlaceSummary
    let regionName: String
    var picked = false
    var busy = false
    let open: () -> Void
    var toggle: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    PlaceThumbnail(url: place.thumbnailUrl, size: 64, radius: 12)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(place.title)
                            .font(.egBody(15, .bold))
                            .foregroundStyle(Color.EG.textTitle)
                            .lineLimit(1)
                        if let category = PlaceCategory.name(for: place.contentTypeId) {
                            EGTag(category, tone: PlaceCategory.tone(for: place.contentTypeId))
                        }
                        Text(regionName)
                            .font(.egCaptionSmall)
                            .foregroundStyle(Color.EG.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("장소 정보 보기")

            if let toggle {
                Button(action: toggle) {
                    Group {
                        if busy {
                            ProgressView().tint(Color.EG.textTitle)
                        } else {
                            Text(picked ? "✓ 담음" : "+ 추가")
                        }
                    }
                    .frame(minWidth: 52)
                }
                .buttonStyle(.eg(picked ? .secondary : .primary, size: .small))
                .disabled(busy)
                .accessibilityLabel(picked ? "\(place.title) 빼기" : "\(place.title) 일정에 추가")
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(picked ? Color.EG.green : Color.EG.lineSoft, lineWidth: 2))
    }
}

/// 최근 검색어 칩 — 누르면 다시 검색, ✕로 지움
private struct RecentChip: View {
    let word: String
    let pick: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button(action: pick) {
                Text(word)
                    .font(.egBody(13, .bold, relativeTo: .subheadline))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(minHeight: 34)
            }
            .buttonStyle(.plain)
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(Color.EG.lineDashed)
                    .frame(width: 24, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(word) 최근 검색에서 지우기")
        }
        .padding(.leading, 13)
        .padding(.trailing, 4)
        .background(Capsule().fill(Color.EG.surface))
        .overlay(Capsule().strokeBorder(Color.EG.lineMuted, lineWidth: 2))
    }
}

// MARK: - 같이 쓰는 조각

/// 담을 날 고르기 ("1일차 ▾")
struct TripDayMenu: View {
    let days: [TripDay]
    @Binding var selection: Int

    var body: some View {
        Menu {
            Picker("담을 날", selection: $selection) {
                ForEach(days) { day in
                    Text("\(day.dayNumber)일차 · \(day.date.monthDay)").tag(day.dayNumber)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("\(selection)일차")
                    .font(.egDisplay(17, relativeTo: .headline))
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .heavy))
            }
            .foregroundStyle(Color.EG.textTitle)
            .padding(.horizontal, 18)
            .frame(height: 56)
            .background(Capsule().fill(Color.EG.surface))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
        }
        .accessibilityLabel("담을 날: \(selection)일차")
    }
}

/// 장소 사진. 없거나 못 불러오면 그림 아이콘
struct PlaceThumbnail: View {
    let url: URL?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: size * 0.32))
                    .foregroundStyle(Color.EG.lineDashed)
            }
        }
        .frame(width: size, height: size)
        .background(Color.EG.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

extension PlaceCategory {
    /// 분류 태그 색 (시안: 관광지 초록 · 음식점 노랑 · 그 밖 흐림)
    static func tone(for contentTypeId: String?) -> EGTag.Tone {
        switch contentTypeId {
        case "12": return .green
        case "39": return .warning
        default: return .neutral
        }
    }
}
