//
//  SharedCourseView.swift
//  evergarden
//
//  공유된 코스 미리보기 (COMM-03) — 디자인 캔버스 'SharedCourse'
//  위: 플래너와 같은 코스 지도(번호 핀 · 동선 · 이동 반경) + 총 이동 · 반경 요약
//  아래 시트: '공유된 여행 코스 · 미리보기' 배지 · 제목 · 글쓴이 · 지역 · 기간 · 장소 수
//            → 일차 탭 → 장소 목록(구간 직선거리 · 메모, 누르면 장소 정보) → 내 일정으로 가져오기
//  읽기 전용이에요. 고치려면 가져와서 내 일정에서 고쳐요
//
import MapKit
import SwiftUI

struct SharedCourseView: View {
    let course: SharedCourseSummary
    let authorName: String
    /// 내 글이면 가져오기 버튼을 숨겨요
    let canImport: Bool
    /// 원본이나 게시물이 지워졌으면 상세도 다시 받아요
    var onGone: () -> Void = {}

    @State private var model: SharedCourseModel
    @State private var showImport = false
    @State private var importedTrip: TripDetail?
    @State private var openedStop: PlaceSummary?
    @Namespace private var mapScope
    @Environment(\.dismiss) private var dismiss

    init(postId: Int64, course: SharedCourseSummary, authorName: String, canImport: Bool,
         onGone: @escaping () -> Void = {}) {
        self.course = course
        self.authorName = authorName
        self.canImport = canImport
        self.onGone = onGone
        _model = State(initialValue: SharedCourseModel(postId: postId))
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                EGLoadingView().egPixelBackground(.community)
            case .failed(let error):
                EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
                    .egPixelBackground(.community)
            case .gone:
                EGEmptyStateView(title: "삭제된 여행 코스예요",
                                 message: "작성자가 원본 일정이나 게시물을 지워서 볼 수 없어요.") {
                    Button("게시물로 돌아가기") { dismiss() }
                        .buttonStyle(.eg(.secondary, size: .medium))
                }
                .egPixelBackground(.community)
            case .loaded:
                if let trip = model.trip { content(trip) }
            }
        }
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("게시물로 돌아가기")
            .padding(.leading, 16)
            .padding(.top, 4)
        }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { if model.trip == nil { await model.load() } }
        .task { await RegionCatalog.shared.loadIfNeeded() }
        .onChange(of: model.phase) { _, phase in
            if phase == .gone { onGone() }
        }
        .egSheet(isPresented: $showImport, title: "언제 떠나세요?") {
            CourseImportSheet(postId: model.postId, course: course,
                              onDone: { trip in
                                  Task {
                                      // 시트가 닫히는 애니메이션 뒤에 열어요
                                      try? await Task.sleep(for: .milliseconds(450))
                                      importedTrip = trip
                                  }
                              },
                              onSourceGone: { Task { await model.load() } })
        }
        .navigationDestination(item: $importedTrip) { trip in
            TripDetailView(model: TripDetailModel(loaded: trip))
        }
        .navigationDestination(item: $openedStop) { place in
            PlaceDetailView(placeId: place.placeId, summary: place)
        }
    }

    // MARK: - 본문

    private func content(_ trip: TripDetail) -> some View {
        ZStack(alignment: .top) {
            TripDayMap(day: model.currentDay, scope: mapScope)
                .frame(height: 400)
                .ignoresSafeArea(edges: .top)

            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 290)
                    .overlay(alignment: .top) {
                        CourseSummary(places: model.currentDay?.places.map(\.place) ?? [])
                            .padding(.top, 2)
                    }
                    .overlay(alignment: .bottomLeading) {
                        MapScaleView(scope: mapScope)
                            .mapControlVisibility(.visible)
                            .padding(.leading, 16)
                            .padding(.bottom, 34)
                    }
                    .allowsHitTesting(false)
                sheet(trip)
            }
        }
        .mapScope(mapScope)
        .background(Color.EG.background)
    }

    private func sheet(_ trip: TripDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header(trip)
            dayTabs
            stopList
                .frame(maxHeight: .infinity, alignment: .top)
            if canImport { importBar }
        }
        .padding(.top, 18)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .plannerMapSheet()
    }

    private func header(_ trip: TripDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("공유된 여행 코스 · 미리보기", systemImage: "eye")
                .font(.egBody(12, .bold))
                .foregroundStyle(Color(hex: "#22331C"))
                .padding(.horizontal, 9)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color(hex: "#CFE6C6")))
            Text(trip.title)
                .font(.egDisplay(26, relativeTo: .title))
                .foregroundStyle(Color.EG.textBody)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            (Text(authorName).font(.egBody(13, .bold)).foregroundColor(Color.EG.textBody)
                + Text(" · " + subtitle(trip)).font(.egBody(13)).foregroundColor(Color.EG.textSecondary))
                .lineLimit(2)
        }
    }

    /// "제주시, 서귀포시 · 1박 2일 · 4곳" (원본 날짜는 가져오면 바뀌어서 길이만 보여요)
    private func subtitle(_ trip: TripDetail) -> String {
        let regions = trip.regions.map { RegionCatalog.shared.displayName($0) }.joined(separator: ", ")
        let parts = [regions.isEmpty ? nil : regions,
                     TripFormatting.length(trip.startDate, trip.endDate),
                     "\(trip.placeCount)곳"]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }

    private var dayTabs: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.days) { day in
                        let selected = day.dayNumber == model.currentDay?.dayNumber
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) { model.selectedDay = day.dayNumber }
                        } label: {
                            Text("\(day.dayNumber)일차")
                                .font(.egDisplay(16, relativeTo: .subheadline))
                                .foregroundStyle(Color.EG.textTitle)
                                .padding(.horizontal, 16)
                                .frame(height: 40)
                                .background(Capsule().fill(selected ? Color.EG.buttonPrimary : Color.EG.surface))
                                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 2)
            }
            if let places = model.currentDay?.places, places.count >= 2 {
                Text("이동 \(GeoDistance.text(meters: GeoDistance.total(places.map(\.place))))")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var stopList: some View {
        let places = model.currentDay?.places ?? []
        if places.isEmpty {
            Text("이 날은 담은 장소가 없어요.")
                .font(.egCaption)
                .foregroundStyle(Color.EG.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(places.enumerated()), id: \.element.id) { index, stop in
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
                            SharedStopRow(number: index + 1, stop: stop)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("장소 정보 보기")
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var importBar: some View {
        VStack(spacing: 8) {
            Text("장소와 순서 · 메모가 내 일정으로 복사돼요. 원본은 바뀌지 않아요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .multilineTextAlignment(.center)
            Button("내 일정으로 가져오기") { showImport = true }
                .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
        }
        .padding(.top, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.EG.lineSoft).frame(height: 2)
        }
    }
}

// MARK: - 장소 한 줄 (읽기 전용, 메모 말풍선)

private struct SharedStopRow: View {
    let number: Int
    let stop: TripPlace

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.egDisplay(16, relativeTo: .subheadline))
                .foregroundStyle(Color.EG.textTitle)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.EG.buttonPrimary))
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                (Text(stop.place.title).font(.egBody(15, .bold)).foregroundColor(Color.EG.textBody)
                    + Text(category.map { " · \($0)" } ?? "").font(.egBody(12)).foregroundColor(Color.EG.textSecondary))
                    .lineLimit(2)
                if let memo = stop.memo, !memo.isEmpty {
                    Text(memo)
                        .font(.egBody(12))
                        .foregroundStyle(Color(hex: "#5E4636"))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 2,
                                                           bottomTrailingRadius: 10, topTrailingRadius: 10)
                            .fill(Color(hex: "#FFF1C9")))
                }
            }
            .padding(.top, 5)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.EG.lineDashed)
                .padding(.top, 10)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(number)번째, \(stop.place.title)\(stop.memo.map { ", 메모 \($0)" } ?? "")")
    }

    private var category: String? { PlaceCategory.name(for: stop.place.contentTypeId) }
}
