//
//  TripDetailView.swift
//  evergarden
//
//  일정 상세 · PLAN-03 — 디자인 캔버스 '3 플래너 › PlannerDetail'
//  - 위: 그날 장소를 순서대로 잇는 지도 (거리·반경 표시는 7번 '코스 지도' 단계)
//  - 아래 시트: 제목 · 일자 탭 · 장소 목록(구간 직선거리, 누르면 장소 상세) · 장소 검색 · AI 순서 정리
//  - 연필 버튼: 일정 수정 시트 (이름 · 기간 · 여행지 · 삭제)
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
        .navigationDestination(item: $openedStop) { place in
            PlaceDetailView(placeId: place.placeId, summary: place)
        }
        .task { if model.trip == nil { await model.load() } }
        // 부제의 "제주 제주시"처럼 시/도를 붙이려면 지역 목록이 필요
        .task { await RegionCatalog.shared.loadIfNeeded() }
    }

    // MARK: - 본문

    private func content(_ trip: TripDetail) -> some View {
        ZStack(alignment: .top) {
            TripDayMap(day: model.currentDay)
                .frame(height: 420)
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 0) {
                // 지도 영역은 비워 두어 지도를 움직일 수 있게
                Color.clear
                    .frame(height: 330)
                    .allowsHitTesting(false)
                sheet(trip)
            }
        }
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
                Button {
                    // TODO: 커뮤니티 단계 — 코스 공유(게시물 작성)
                    toast = EGToast("커뮤니티 공유는 곧 추가돼요.")
                } label: {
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

    private func sheet(_ trip: TripDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(trip)
            dayTabs
            stopList
                .frame(maxHeight: .infinity, alignment: .top)
            actions
            aiCard
        }
        .padding(.top, 18)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                .fill(Color.EG.background)
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                .stroke(Color.EG.outline, lineWidth: 3)
                .frame(height: 60)
                .mask(alignment: .top) { Rectangle().frame(height: 31) }
        }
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

            Button("주변 5km 추천") {
                // TODO: 8번 단계 — 주변 추천
                toast = EGToast("주변 추천은 곧 추가돼요.")
            }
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
            Button("미리보기") {
                // TODO: 8번 단계 — AI 순서 정리
                toast = EGToast("AI 순서 정리는 곧 추가돼요.")
            }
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

/// 그날 장소를 번호 핀으로 찍고 방문 순서대로 잇는 지도
private struct TripDayMap: View {
    let day: TripDay?
    @State private var position: MapCameraPosition = .automatic

    private var places: [PlaceSummary] { day?.places.map(\.place) ?? [] }

    var body: some View {
        Map(position: $position) {
            if places.count >= 2 {
                MapPolyline(coordinates: places.map(\.coordinate))
                    .stroke(Color.EG.errorLine, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round, dash: [10, 7]))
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
        .overlay {
            if places.isEmpty {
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
        .onAppear { reposition() }
        // 날을 바꾸거나 장소를 담고 뺐을 때 다시 맞춤
        .onChange(of: day?.dayNumber) { _, _ in reposition() }
        .onChange(of: places.map(\.placeId)) { _, _ in reposition() }
        .accessibilityLabel(mapLabel)
    }

    private var mapLabel: String {
        guard let day else { return "지도" }
        return places.isEmpty ? "\(day.dayNumber)일차 지도, 장소 없음" : "\(day.dayNumber)일차 동선 지도, \(places.count)곳"
    }

    /// 장소가 있으면 모두 보이게, 없으면 한국 전체
    private func reposition() {
        withAnimation(.easeInOut(duration: 0.4)) {
            if places.isEmpty {
                position = .region(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: 36.3, longitude: 127.8),
                    span: MKCoordinateSpan(latitudeDelta: 5.5, longitudeDelta: 5.5)))
            } else if places.count == 1, let only = places.first {
                // 한 곳뿐이면 .automatic이 너무 가깝게 잡아 지도가 비어 보임 — 동네가 보이는 정도로
                position = .region(MKCoordinateRegion(
                    center: only.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.06, longitudeDelta: 0.06)))
            } else {
                position = .automatic
            }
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
