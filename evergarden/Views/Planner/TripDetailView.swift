//
//  TripDetailView.swift
//  evergarden
//
//  일정 상세 · PLAN-03 — 디자인 캔버스 '3 플래너 › PlannerDetail'
//  - 위: 코스 지도 (PLAN-10) — 그날 동선 · 구간 직선거리 · 이동 반경 · 총 이동 요약 · 축척
//  - 아래 시트: 제목 · 일자 탭 · 장소 목록(구간 직선거리, 누르면 장소 상세) · 장소 검색 · 주변 추천 · AI 순서 정리
//  - 연필 버튼: 일정 수정 시트 (이름 · 기간 · 여행지 · 삭제)
//  - 공유 버튼: 이 코스를 골라 둔 게시물 쓰기(COMM-04) → 올리면 그 게시물 상세로
//
import MapKit
import SwiftUI

struct TripDetailView: View {
    /// 수정·삭제 뒤 목록을 맞추도록 알림
    var onChanged: () -> Void = {}
    var onDeleted: (Int64) -> Void = { _ in }

    @State private var model: TripDetailModel
    @State private var toast: EGToast?
    @State private var showEdit = false
    @State private var askDelete = false
    @State private var isDeleting = false
    @State private var showSearch = false
    @State private var openedStop: PlaceSummary?
    /// '다른 날로'를 눌러 옮길 날을 고르는 중인 장소 (날이 셋 이상일 때)
    @State private var movingStop: TripPlace?
    @Namespace private var mapScope
    @State private var showNearby = false
    @State private var showArrange = false
    @State private var showShare = false
    /// 방금 커뮤니티에 올린 게시물 — 상세로 가요
    @State private var postedPost: PostSummary?
    @Environment(\.dismiss) private var dismiss

    init(model: TripDetailModel, onChanged: @escaping () -> Void = {}, onDeleted: @escaping (Int64) -> Void = { _ in }) {
        _model = State(initialValue: model)
        self.onChanged = onChanged
        self.onDeleted = onDeleted
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                EGLoadingView().egPixelBackground(.planner)
            case .failed:
                if let error = model.error {
                    EGErrorStateView(error: error,
                                     retry: { Task { await model.load() } },
                                     back: { dismiss() })
                        .egPixelBackground(.planner)
                }
            case .loaded:
                if let trip = model.trip { content(trip) }
            }
        }
        .overlay(alignment: .top) { topButtons }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 24)
        .egSheet(isPresented: $showEdit, title: "일정 수정") {
            if let trip = model.trip {
                TripEditForm(trip: trip, model: model,
                             onSaved: {
                                 showEdit = false
                                 onChanged()
                                 toast = EGToast("일정을 수정했어요")
                             },
                             onRequestDelete: {
                                 // 시트 위에 확인창을 겹치지 않음: 시트를 닫고 나서 확인창
                                 showEdit = false
                                 Task {
                                     try? await Task.sleep(for: .milliseconds(350))
                                     askDelete = true
                                 }
                             })
            }
        }
        .egConfirm(isPresented: $askDelete,
                   title: "일정을 삭제할까요?",
                   message: "담아 둔 장소도 함께 사라지고\n되돌릴 수 없어요.",
                   confirmTitle: "삭제") {
            Task { await deleteTrip() }
        }
        .navigationDestination(isPresented: $showSearch) {
            if let trip = model.trip {
                PlaceSearchView(model: PlaceSearchModel(trip: trip, day: model.currentDay?.dayNumber ?? 1)) { changed in
                    guard changed else { return }
                    Task {
                        await model.load()
                        onChanged()
                    }
                }
            }
        }
        .confirmationDialog("어느 날로 옮길까요?",
                            isPresented: Binding(get: { movingStop != nil }, set: { if !$0 { movingStop = nil } }),
                            titleVisibility: .visible,
                            presenting: movingStop) { stop in
            ForEach(model.days.filter { $0.dayNumber != stop.dayNumber }) { day in
                Button("\(day.dayNumber)일차 \(day.date.monthDay)") {
                    Task { await movePlace(stop, toDay: day.dayNumber) }
                }
            }
            Button("취소", role: .cancel) {}
        }
        .navigationDestination(isPresented: $showNearby) {
            if let day = model.currentDay {
                NearbyPlacesView(model: NearbyPlacesModel(tripId: model.tripId, day: day)) { added in
                    Task {
                        await model.load()
                        onChanged()
                        toast = EGToast("\(day.dayNumber)일차에 \(added)곳을 담았어요")
                    }
                }
            }
        }
        .navigationDestination(isPresented: $showArrange) {
            AutoArrangeView(model: AutoArrangeModel(detail: model)) { day, snapshot, before, after in
                model.selectedDay = day
                onChanged()
                toast = EGToast("\(day)일차 순서를 바꿨어요 · \(GeoDistance.text(meters: before)) → \(GeoDistance.text(meters: after))",
                                actionTitle: "되돌리기", duration: 6) {
                    Task { await revertOrder(to: snapshot) }
                }
            }
        }
        .navigationDestination(item: $openedStop) { place in
            PlaceDetailView(placeId: place.placeId, summary: place)
        }
        .fullScreenCover(isPresented: $showShare) {
            if let trip = model.trip {
                PostComposeView(course: TripSummary(trip)) { posted in
                    toast = EGToast("커뮤니티에 코스를 올렸어요")
                    postedPost = posted.summary
                }
            }
        }
        .navigationDestination(item: $postedPost) { post in
            PostDetailView(post: post,
                           onUpdate: { _ in },
                           onDelete: { _, byMe in
                               if byMe { toast = EGToast("게시물을 삭제했어요") }
                           })
        }
        .task { if model.trip == nil { await model.load() } }
        // 부제의 "제주 제주시"처럼 시/도를 붙이려면 지역 목록이 필요
        .task { await RegionCatalog.shared.loadIfNeeded() }
    }

    // MARK: - 본문

    private func content(_ trip: TripDetail) -> some View {
        // 시트는 손잡이 · 제목을 끌어 지도 위로 펼치거나 내릴 수 있어요 (ResizableMapSheet)
        ResizableMapSheet(
            defaultTop: 330,
            minTop: 56,
            // 접으면 제목 · 날 탭까지 보이고, 버튼 · AI 카드는 아래로 가려져요
            minSheetHeight: 150,
            contentMinHeight: 420,
            map: { coveredBottom in
                TripDayMap(day: model.currentDay, scope: mapScope, bottomInset: coveredBottom + 10, showsEmptyHint: false)
            },
            overlay: {
                // 요약 · 축척 — 시트 바로 위 칸에 얹어 시트를 따라 움직여요
                Color.clear
                    .overlay(alignment: .top) {
                        CourseSummary(places: model.currentDay?.places.map(\.place) ?? [])
                            .padding(.top, 2)
                    }
                    .overlay {
                        if model.currentDay?.places.isEmpty ?? true {
                            Text("담은 장소가 지도에 표시돼요")
                                .font(.egCaption)
                                .foregroundStyle(Color.EG.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color.EG.surface.opacity(0.94)))
                                .overlay(Capsule().strokeBorder(Color.EG.lineSoft, lineWidth: 1.5))
                                .padding(.top, 60)
                        }
                    }
                    // 축척은 오른쪽 — 왼쪽 아래 애플 지도 로고와 안 겹치게
                    .overlay(alignment: .bottomTrailing) {
                        MapScaleView(alignment: .trailing, scope: mapScope)
                            .mapControlVisibility(.visible)
                            .padding(.trailing, 16)
                            .padding(.bottom, 34)
                    }
            },
            sheet: { handle in sheet(trip, handle: handle) }
        )
        .mapScope(mapScope)
        .background(Color.EG.background)
    }

    private var topButtons: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("뒤로")

            Spacer()

            if model.trip != nil {
                Button { showShare = true } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .semibold))
                }
                .buttonStyle(.egIcon)
                .accessibilityLabel("커뮤니티에 코스 공유")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: - 아래 시트

    private func sheet(_ trip: TripDetail, handle: SheetDragHandle) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // 제목 줄을 끌어 시트 높이를 바꿔요
            header(trip)
                .sheetDragHandle(handle)
            dayTabs
            stopList
                .frame(maxHeight: .infinity, alignment: .top)
            actions
            aiCard
        }
        .padding(.top, 18)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .plannerMapSheet()
    }

    private func header(_ trip: TripDetail) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.title)
                    .font(.egDisplay(26, relativeTo: .title))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle(trip))
                    .font(.egCaption)
                    .foregroundStyle(Color.EG.textSecondary)
            }
            Spacer(minLength: 0)
            Button { showEdit = true } label: {
                Image(systemName: "pencil").font(.system(size: 15, weight: .bold))
            }
            .buttonStyle(EGIconButtonStyle(diameter: 40))
            .accessibilityLabel("일정 이름·날짜·여행지 수정")
        }
    }

    private func subtitle(_ trip: TripDetail) -> String {
        let regions = trip.regions.map { RegionCatalog.shared.displayName($0) }.joined(separator: ", ")
        let period = TripFormatting.period(trip.startDate, trip.endDate)
        return regions.isEmpty ? period : "\(period) · \(regions)"
    }

    private var dayTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.days) { day in
                    let selected = day.dayNumber == model.currentDay?.dayNumber
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { model.selectedDay = day.dayNumber }
                    } label: {
                        Text("\(day.dayNumber)일차 \(day.date.monthDay)")
                            .font(.egDisplay(16, relativeTo: .subheadline))
                            .foregroundStyle(Color.EG.textTitle)
                            .padding(.horizontal, 16)
                            .frame(height: 40)
                            .background(Capsule().fill(selected ? Color.EG.buttonPrimary : Color.EG.surface))
                            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    // 꾹 누르면 이 날 장소를 통째로 다른 날과 바꾸거나 옮김 (보이스오버에서는 동작 목록으로)
                    .contentShape(.contextMenuPreview, Capsule())
                    .contextMenu { dayMenu(day) }
                }
            }
            .padding(.vertical, 2)
        }
    }

    @ViewBuilder
    private func dayMenu(_ day: TripDay) -> some View {
        let others = model.days.filter { $0.dayNumber != day.dayNumber }
        ForEach(others) { other in
            Section("\(other.dayNumber)일차 \(other.date.monthDay)") {
                Button {
                    Task { await swapDays(day.dayNumber, other.dayNumber) }
                } label: {
                    Label("\(other.dayNumber)일차와 바꾸기", systemImage: "arrow.left.arrow.right")
                }
                .disabled(day.places.isEmpty && other.places.isEmpty)

                Button {
                    Task { await appendDay(day.dayNumber, to: other.dayNumber) }
                } label: {
                    Label("\(other.dayNumber)일차 뒤로 모두 옮기기", systemImage: "arrow.turn.down.right")
                }
                .disabled(day.places.isEmpty)
            }
        }
    }

    @ViewBuilder
    private var stopList: some View {
        let places = model.currentDay?.places ?? []
        if places.isEmpty {
            Text("이 날은 아직 담은 장소가 없어요.\n장소를 검색하거나 주변 추천에서 담아 보세요.")
                .font(.egCaption)
                .lineSpacing(3)
                .foregroundStyle(Color.EG.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
        } else {
            // 꾹 눌러 끌면 순서 바꾸기 · 왼쪽으로 밀면 빼기 · 오른쪽으로 밀면 다른 날로
            List {
                ForEach(Array(places.enumerated()), id: \.element.id) { index, stop in
                    stopRow(stop, index: index, in: places)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .onMove { source, destination in
                    guard let day = model.currentDay?.dayNumber else { return }
                    Task { await movePlaces(inDay: day, from: source, to: destination) }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .environment(\.defaultMinListRowHeight, 1)
        }
    }

    private func stopRow(_ stop: TripPlace, index: Int, in places: [TripPlace]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if index > 0 {
                Text("직선 \(GeoDistance.text(meters: GeoDistance.meters(places[index - 1].place, stop.place)))")
                    .font(.egBody(12, .bold, relativeTo: .caption))
                    .foregroundStyle(Color.EG.errorLine)
                    .padding(.leading, 22)
                    .padding(.vertical, 2)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .stroke(Color.EG.buttonDanger, style: StrokeStyle(lineWidth: 3, dash: [5, 4]))
                            .frame(width: 0)
                    }
                    .padding(.leading, 15)
                    .accessibilityHidden(true)
            }
            Button { openedStop = stop.place } label: {
                StopRow(number: index + 1, stop: stop)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityHint("장소 정보 보기")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                Task { await removePlace(stop) }
            } label: {
                Label("빼기", systemImage: "trash")
            }
            .tint(Color.EG.buttonDanger)
        }
        .swipeActions(edge: .leading) {
            if model.days.count > 1 {
                Button { askMoveDay(stop) } label: {
                    Label("다른 날로", systemImage: "calendar")
                }
                .tint(Color.EG.green)
            }
        }
        // 끌기·밀기가 어려운 경우(보이스오버 등)
        .accessibilityAction(named: "위로 옮기기") {
            guard index > 0, let day = model.currentDay?.dayNumber else { return }
            Task { await movePlaces(inDay: day, from: IndexSet(integer: index), to: index - 1) }
        }
        .accessibilityAction(named: "아래로 옮기기") {
            guard index < places.count - 1, let day = model.currentDay?.dayNumber else { return }
            Task { await movePlaces(inDay: day, from: IndexSet(integer: index), to: index + 2) }
        }
        .accessibilityAction(named: "다른 날로 옮기기") { askMoveDay(stop) }
        .accessibilityAction(named: "일정에서 빼기") { Task { await removePlace(stop) } }
    }

    // MARK: - 순서 바꾸기 · 옮기기 · 빼기

    private func movePlaces(inDay day: Int, from source: IndexSet, to destination: Int) async {
        do {
            try await model.move(inDay: day, from: source, to: destination)
            onChanged()
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast("순서를 바꾸지 못했어요. \(error.userMessage)") }
        } catch {}
    }

    private func swapDays(_ first: Int, _ second: Int) async {
        do {
            guard let before = try await model.swapDays(first, second) else { return }
            onChanged()
            toast = EGToast("\(first)일차와 \(second)일차를 바꿨어요", actionTitle: "되돌리기", duration: 6) {
                Task { await revertOrder(to: before) }
            }
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast("날을 바꾸지 못했어요. \(error.userMessage)") }
        } catch {}
    }

    private func appendDay(_ source: Int, to target: Int) async {
        do {
            guard let before = try await model.appendDay(source, to: target) else { return }
            onChanged()
            toast = EGToast("\(source)일차 장소를 \(target)일차 뒤로 옮겼어요", actionTitle: "되돌리기", duration: 6) {
                Task { await revertOrder(to: before) }
            }
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast("장소를 옮기지 못했어요. \(error.userMessage)") }
        } catch {}
    }

    private func revertOrder(to snapshot: TripDetail) async {
        do {
            if try await model.revertOrder(to: snapshot) {
                onChanged()
                toast = EGToast("되돌렸어요")
            } else {
                toast = EGToast("그사이 장소가 바뀌어서 되돌릴 수 없어요")
            }
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast("되돌리지 못했어요. \(error.userMessage)") }
        } catch {}
    }

    /// 날이 둘뿐이면 바로 옮기고, 더 많으면 고르게 함
    private func askMoveDay(_ stop: TripPlace) {
        let others = model.days.filter { $0.dayNumber != stop.dayNumber }
        if others.count == 1, let only = others.first {
            Task { await movePlace(stop, toDay: only.dayNumber) }
        } else if !others.isEmpty {
            movingStop = stop
        }
    }

    private func movePlace(_ stop: TripPlace, toDay day: Int) async {
        do {
            try await model.move(stop, toDay: day)
            onChanged()
            toast = EGToast("\(day)일차로 옮겼어요 · \(stop.place.title)", actionTitle: "보기") {
                withAnimation(.easeOut(duration: 0.2)) { model.selectedDay = day }
            }
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast(error.userMessage) }
        } catch {}
    }

    private func removePlace(_ stop: TripPlace) async {
        do {
            try await model.remove(stop)
            onChanged()
            toast = EGToast("\(stop.dayNumber)일차에서 뺐어요 · \(stop.place.title)", actionTitle: "되돌리기", duration: 6) {
                Task {
                    do {
                        try await model.restore(stop)
                        onChanged()
                    } catch let error as APIError {
                        if error.kind != .cancelled { toast = EGToast(error.userMessage) }
                    } catch {}
                }
            }
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast("장소를 빼지 못했어요. \(error.userMessage)") }
        } catch {}
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("+ 장소 검색") { showSearch = true }
            .buttonStyle(.eg(.secondary, size: .small, fullWidth: true))

            Button("주변 5km 추천") { showNearby = true }
            .buttonStyle(.eg(.secondary, size: .small, fullWidth: true))
            .disabled(model.currentDay?.places.isEmpty ?? true)
        }
    }

    private var aiCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("AI 순서 정리")
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.textBody)
                Text(model.hasAnyPlace ? "이동이 짧은 순서를 미리 볼 수 있어요" : "장소를 담으면 쓸 수 있어요")
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.greenText)
            }
            Spacer(minLength: 0)
            Button("미리보기") { showArrange = true }
            .buttonStyle(.eg(.confirm, size: .small))
            // 장소가 하나도 없으면 서버가 400으로 거부함 (명세에는 없음, 백엔드에 전달함)
            .disabled(!model.hasAnyPlace)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.greenTint))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    // MARK: - 삭제

    private func deleteTrip() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await model.delete()
            onDeleted(model.tripId)
            dismiss()
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast(error.userMessage) }
        } catch {}
    }
}

// MARK: - 장소 한 줄

private struct StopRow: View {
    let number: Int
    let stop: TripPlace

    var body: some View {
        HStack(spacing: 12) {
            Text("\(number)")
                .font(.egDisplay(16, relativeTo: .subheadline))
                .foregroundStyle(Color.EG.textTitle)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.EG.buttonPrimary))
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(stop.place.title)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
                if let category = PlaceCategory.name(for: stop.place.contentTypeId) {
                    Text(category)
                        .font(.egCaptionSmall)
                        .foregroundStyle(Color.EG.textSecondary)
                }
            }
            Spacer(minLength: 0)
            // 시안의 '순서 변경' 손잡이 — 꾹 눌러 끌면 순서가 바뀜
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.EG.lineDashed)
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(number)번째, \(stop.place.title)")
    }
}

// MARK: - 지도

/// 그날 장소를 번호 핀으로 찍고 방문 순서대로 잇는 코스 지도 (PLAN-10)
/// - 이동 반경을 점선 원으로, 구간 직선거리를 선 가운데에 표시 (화면에서 짧은 구간은 생략 — 목록엔 나옴)
/// - 총 이동·반경 요약과 축척은 지도 위 빈 곳에 따로 둠 (`CourseSummary`, `MapScaleView`)
/// - 커뮤니티의 공유 코스 미리보기(SharedCourseView)도 같이 써요
struct TripDayMap: View {
    let day: TripDay?
    let scope: Namespace.ID
    /// 아래 시트가 가리는 높이 — 그 위에 코스를 맞춰요
    var bottomInset: CGFloat = 100
    /// 장소가 없을 때 지도 가운데 안내. 일정 상세는 시트를 따라 움직이게 밖에서 따로 그려요
    var showsEmptyHint: Bool = true
    @State private var position: MapCameraPosition = .automatic
    /// 구간 라벨을 화면 길이로 거르려고 기억 — 지도 1포인트(MKMapPoint)당 화면 포인트
    @State private var screenPerMapPoint: Double = 0
    @State private var mapWidth: Double = 0

    private var places: [PlaceSummary] { day?.places.map(\.place) ?? [] }
    private var radius: (center: CLLocationCoordinate2D, meters: Double)? {
        places.count >= 2 ? GeoDistance.radius(places) : nil
    }

    /// 원이 핀에 딱 붙지 않게 조금 넓게 그림 (숫자는 실제 반경)
    private static let circlePadding = 1.15
    /// 이보다 짧게 보이는 구간은 라벨이 핀에 가려 생략
    private static let minLegLength = 90.0

    var body: some View {
        Map(position: $position, scope: scope) {
            if let radius {
                MapCircle(center: radius.center, radius: max(radius.meters * Self.circlePadding, 150))
                    .foregroundStyle(Color.EG.buttonPrimary.opacity(0.14))
                    .stroke(Color.EG.buttonDanger, style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
            }
            if places.count >= 2 {
                MapPolyline(coordinates: places.map(\.coordinate))
                    .stroke(Color.EG.errorLine, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [10, 7]))
            }
            ForEach(legs, id: \.index) { leg in
                Annotation("", coordinate: leg.middle, anchor: .center) {
                    Text(GeoDistance.text(meters: leg.meters))
                        .font(.egBody(12, .bold, relativeTo: .caption))
                        .foregroundStyle(Color.EG.errorLine)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.EG.surface))
                        .overlay(Capsule().strokeBorder(Color.EG.errorLine, lineWidth: 2))
                        .accessibilityHidden(true)
                }
            }
            ForEach(Array(places.enumerated()), id: \.offset) { index, place in
                Annotation(place.title, coordinate: place.coordinate, anchor: .center) {
                    Text("\(index + 1)")
                        .font(.egDisplay(18, relativeTo: .headline))
                        .foregroundStyle(Color.EG.textTitle)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.EG.buttonPrimary))
                        .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 3))
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { }
        // 위는 버튼·요약, 아래는 시트에 가리므로 그 사이에 코스를 맞춤
        .safeAreaPadding(.top, 128)
        .safeAreaPadding(.bottom, bottomInset)
        .overlay {
            if places.isEmpty && showsEmptyHint {
                Text("담은 장소가 지도에 표시돼요")
                    .font(.egCaption)
                    .foregroundStyle(Color.EG.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.EG.surface.opacity(0.94)))
                    .overlay(Capsule().strokeBorder(Color.EG.lineSoft, lineWidth: 1.5))
                    .offset(y: -40)
            }
        }
        .onGeometryChange(for: Double.self) { $0.size.width } action: { mapWidth = $0 }
        .onMapCameraChange(frequency: .onEnd) { context in
            screenPerMapPoint = context.rect.size.width > 0 ? mapWidth / context.rect.size.width : 0
        }
        .onAppear { reposition() }
        // 날을 바꾸거나 장소를 담고 뺐을 때 다시 맞춤
        .onChange(of: day?.dayNumber) { _, _ in reposition() }
        .onChange(of: places.map(\.placeId)) { _, _ in reposition() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(mapLabel)
    }

    private struct Leg {
        let index: Int
        let middle: CLLocationCoordinate2D
        let meters: Double
    }

    /// 화면에서 충분히 긴 구간만
    private var legs: [Leg] {
        guard places.count >= 2, screenPerMapPoint > 0 else { return [] }
        return zip(places, places.dropFirst()).enumerated().compactMap { index, pair in
            let (a, b) = (MKMapPoint(pair.0.coordinate), MKMapPoint(pair.1.coordinate))
            let length = hypot(b.x - a.x, b.y - a.y) * screenPerMapPoint
            guard length >= Self.minLegLength else { return nil }
            let middle = MKMapPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2).coordinate
            return Leg(index: index, middle: middle, meters: GeoDistance.meters(pair.0, pair.1))
        }
    }

    private var mapLabel: String {
        guard let day else { return "지도" }
        if places.isEmpty { return "\(day.dayNumber)일차 지도, 장소 없음" }
        guard let radius else { return "\(day.dayNumber)일차 지도, \(places.count)곳" }
        return "\(day.dayNumber)일차 동선 지도, \(places.count)곳, 총 이동 직선 \(GeoDistance.text(meters: GeoDistance.total(places))), 이동 반경 \(GeoDistance.text(meters: radius.meters))"
    }

    /// 장소가 있으면 반경 원까지 모두 보이게, 없으면 한국 전체
    private func reposition() {
        withAnimation(.easeInOut(duration: 0.4)) {
            if let radius {
                let circle = MKCircle(center: radius.center, radius: max(radius.meters * Self.circlePadding, 150))
                position = .rect(circle.boundingMapRect)
            } else if let only = places.first {
                // 한 곳뿐이면 동네가 보이는 정도로
                position = .region(MKCoordinateRegion(
                    center: only.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.06, longitudeDelta: 0.06)))
            } else {
                position = .region(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: 36.3, longitude: 127.8),
                    span: MKCoordinateSpan(latitudeDelta: 5.5, longitudeDelta: 5.5)))
            }
        }
    }
}

/// 지도 위 요약: 총 이동(직선) · 이동 반경 — 장소가 두 곳 이상일 때만 (공유 코스 미리보기도 같이 써요)
struct CourseSummary: View {
    let places: [PlaceSummary]

    var body: some View {
        if places.count >= 2, let radius = GeoDistance.radius(places) {
            HStack(spacing: 10) {
                item("총 이동 (직선)", GeoDistance.text(meters: GeoDistance.total(places)), Color.EG.textTitle)
                Rectangle().fill(Color.EG.lineSoft).frame(width: 2, height: 30)
                item("이동 반경", GeoDistance.text(meters: radius.meters), Color.EG.errorLine)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surface.opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 1.5))
            .accessibilityHidden(true) // 지도 접근성 라벨에 같은 내용이 있음
        }
    }

    private func item(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.egBody(11, relativeTo: .caption2))
                .foregroundStyle(color == Color.EG.textTitle ? Color.EG.textSecondary : color)
            Text(value)
                .font(.egDisplay(20, relativeTo: .headline))
                .foregroundStyle(color)
        }
    }
}

// MARK: - 미리보기

#Preview("일정 상세") {
    let _ = EGFont.registerAll()
    let gu = RegionSummary(code: "26350", name: "해운대구", level: .sigungu)
    func place(_ id: Int64, _ title: String, _ type: String, _ lat: Double, _ lng: Double) -> PlaceSummary {
        PlaceSummary(placeId: id, contentId: nil, contentTypeId: type, title: title, thumbnailUrl: nil, lat: lat, lng: lng, region: gu)
    }
    let day1 = TripDay(dayNumber: 1, date: DateOnly(year: 2026, month: 12, day: 24), places: [
        TripPlace(tripPlaceId: 1, place: place(1, "해운대해수욕장", "12", 35.1587, 129.1604), dayNumber: 1, sortOrder: 1, memo: nil),
        TripPlace(tripPlaceId: 2, place: place(2, "동백섬", "12", 35.1531, 129.1522), dayNumber: 1, sortOrder: 2, memo: nil),
        TripPlace(tripPlaceId: 3, place: place(3, "해운대 전통시장", "39", 35.1628, 129.1612), dayNumber: 1, sortOrder: 3, memo: nil),
    ])
    let day2 = TripDay(dayNumber: 2, date: DateOnly(year: 2026, month: 12, day: 25), places: [])
    let trip = TripDetail(tripId: 1, title: "부산 바다 산책", startDate: day1.date, endDate: day2.date, status: .upcoming,
                          regions: [gu], placeCount: 3, thumbnailUrl: nil, linkedArchiveId: nil, days: [day1, day2], originTripId: nil)
    return NavigationStack {
        TripDetailView(model: TripDetailModel(loaded: trip))
    }
}
