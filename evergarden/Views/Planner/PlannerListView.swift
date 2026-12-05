//
//  PlannerListView.swift
//  evergarden
//
//  플래너 일정 목록 · PLAN-11 — 디자인 캔버스 '3 플래너 › PlannerList'
//  - 다가오는 여행(진행 중 포함): 강조 카드, D-day
//  - 지난 여행: 흐린 카드, 아카이브 연결 여부
//
import SwiftUI

struct PlannerListView: View {
    @State private var model: PlannerListModel
    @State private var toast: EGToast?
    @State private var path: [TripSummary] = []
    @State private var showCreate = false
    /// 방금 만든 일정 — 상세에 바로 넘겨서 다시 불러오는 동안 빈 화면이 안 보이게
    @State private var justCreated: TripDetail?

    init(model: PlannerListModel = PlannerListModel()) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                content
            }
            .egPixelBackground(.planner)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: TripSummary.self) { trip in
                TripDetailView(model: justCreated?.tripId == trip.tripId
                                   ? TripDetailModel(loaded: justCreated!)
                                   : TripDetailModel(tripId: trip.tripId),
                               onChanged: { Task { await model.reload() } },
                               onDeleted: { tripId in
                                   model.remove(tripId: tripId)
                                   toast = EGToast("일정을 삭제했어요")
                               })
            }
        }
        .egToast($toast)
        .fullScreenCover(isPresented: $showCreate) {
            TripCreateView(suggestions: RegionPicker.frequentRegions(in: model.trips)) { detail in
                // 만든 일정으로 바로 들어가고, 목록은 뒤에서 새로 받음
                justCreated = detail
                path.append(TripSummary(detail))
                Task { await model.reload() }
            }
        }
        .task { await model.loadIfNeeded() }
        // 커뮤니티에서 가져오기 등 다른 화면에서 일정이 생기면 새로 받아요
        .onReceive(NotificationCenter.default.publisher(for: .egTripsChanged)) { _ in
            Task { await model.reload() }
        }
        // 상세에서 나오면 잊음 — 다음에 들어갈 때는 서버에서 새로 받음
        .onChange(of: path) { _, newPath in if newPath.isEmpty { justCreated = nil } }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                Image("pixel_icon_planner")
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(height: 30)
                    .accessibilityHidden(true)
                Text("여행 플래너")
                    .font(.egScreenTitle)
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            Button("+ 새 일정") { showCreate = true }
            .buttonStyle(.eg(.confirm, size: .small))
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    // MARK: - 본문

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()

        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: {
                    Task { await model.reload() }
                })
            }

        case .loaded where model.trips.isEmpty:
            ScrollView {
                EGEmptyStateView(title: "아직 여행 계획이 없어요",
                                 message: "여행지와 기간을 정해서\n첫 일정을 만들어 보세요.") {
                    Button("+ 새 일정") { showCreate = true }
                    .buttonStyle(.eg(.confirm, size: .small))
                }
                .containerRelativeFrame(.vertical) { height, _ in height * 0.8 }
            }
            .refreshable { await model.reload() }

        case .loaded:
            list
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if !model.upcoming.isEmpty {
                    sectionTitle("다가오는 여행", color: .EG.green)
                    ForEach(model.upcoming) { trip in
                        NavigationLink(value: trip) { UpcomingTripCard(trip: trip) }
                            .buttonStyle(.egCard)
                            .task { await model.loadMoreIfNeeded(current: trip) }
                    }
                }

                if !model.past.isEmpty {
                    sectionTitle("지난 여행", color: .EG.textSecondary)
                        .padding(.top, model.upcoming.isEmpty ? 0 : 12)
                    ForEach(model.past) { trip in
                        NavigationLink(value: trip) { PastTripCard(trip: trip) }
                            .buttonStyle(.egCard)
                            .task { await model.loadMoreIfNeeded(current: trip) }
                    }
                }

                if model.isLoadingMore {
                    ProgressView()
                        .tint(Color.EG.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 120) // 하단 탭 바 높이만큼
        }
        .refreshable { await model.reload() }
    }

    private func sectionTitle(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.egBody(15, .bold))
            .foregroundStyle(color)
            .padding(.top, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - 카드

/// 다가오는 여행 — 진한 테두리 카드, 큰 사진, D-day
private struct UpcomingTripCard: View {
    let trip: TripSummary

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            TripThumbnail(url: trip.thumbnailUrl, size: 84, radius: 12)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(trip.title)
                        .font(.egCardTitle)
                        .foregroundStyle(Color.EG.textBody)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let dday = TripFormatting.dday(start: trip.startDate, status: trip.status) {
                        EGTag(dday, tone: trip.status == .ongoing ? .green : .alert)
                    }
                }

                Text("\(TripFormatting.period(trip.startDate, trip.endDate)) · \(TripFormatting.length(trip.startDate, trip.endDate))")
                    .font(.egCaption)
                    .foregroundStyle(Color.EG.textSecondary)

                EGFlowRow(spacing: 5) {
                    ForEach(trip.regions) { region in
                        EGTag(region.name)
                    }
                    Text("· \(trip.placeCount)곳")
                        .font(.egCaptionSmall)
                        .foregroundStyle(Color.EG.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .egCard(.emphasized, padding: 12, radius: 20)
        .accessibilityElement(children: .combine)
    }
}

/// 지난 여행 — 흐린 카드, 작은 사진, 아카이브 연결 여부
private struct PastTripCard: View {
    let trip: TripSummary

    var body: some View {
        HStack(spacing: 12) {
            TripThumbnail(url: trip.thumbnailUrl, size: 56, radius: 10)
                .saturation(0.6)

            VStack(alignment: .leading, spacing: 3) {
                Text(trip.title)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
                Text("\(TripFormatting.period(trip.startDate, trip.endDate)) · \(trip.placeCount)곳")
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.textSecondary)
            }

            Spacer(minLength: 0)

            if trip.linkedArchiveId != nil {
                EGTag("아카이브 연결됨")
            } else {
                EGTag("아카이브 없음", tone: .neutral)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .egCard(.muted, padding: 12, radius: 18)
        .accessibilityElement(children: .combine)
    }
}

/// 일정 대표 사진. 없거나 못 불러오면 플래너 아이콘
private struct TripThumbnail: View {
    let url: URL?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Image("pixel_icon_planner")
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .padding(size * 0.22)
                    .opacity(0.6)
            }
        }
        .frame(width: size, height: size)
        .background(Color.EG.surfaceMuted)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 2))
        .accessibilityHidden(true)
    }
}

// MARK: - 미리보기

#Preview("일정 목록") {
    let _ = EGFont.registerAll()
    let busan = RegionSummary(code: "26", name: "부산광역시", level: .sido)
    let jeju = RegionSummary(code: "50", name: "제주특별자치도", level: .sido)
    let today = DateOnly.today
    func shifted(_ days: Int) -> DateOnly {
        DateOnly(today.startOfDay().addingTimeInterval(Double(days) * 86_400))
    }
    return PlannerListView(model: PlannerListModel(preview: [
        TripSummary(tripId: 1, title: "부산 바다 산책", startDate: shifted(20), endDate: shifted(21), status: .upcoming,
                    regions: [busan], placeCount: 6, thumbnailUrl: nil, linkedArchiveId: nil),
        TripSummary(tripId: 2, title: "제주 겨울 귤밭", startDate: shifted(47), endDate: shifted(49), status: .upcoming,
                    regions: [jeju, busan], placeCount: 9, thumbnailUrl: nil, linkedArchiveId: nil),
        TripSummary(tripId: 3, title: "경주 봄 소풍", startDate: shifted(-200), endDate: shifted(-199), status: .past,
                    regions: [], placeCount: 5, thumbnailUrl: nil, linkedArchiveId: 7),
        TripSummary(tripId: 4, title: "전주 한옥 투어", startDate: shifted(-400), endDate: shifted(-400), status: .past,
                    regions: [], placeCount: 4, thumbnailUrl: nil, linkedArchiveId: nil),
    ]))
}
