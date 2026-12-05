//
//  PlaceDetailView.swift
//  evergarden
//
//  장소 상세 · PLAN-07 — 디자인 캔버스 '3 플래너 › PlaceDetail'
//  - 위: 사진(여러 장이면 넘겨 보기 · "1 / 5")
//  - 분류 · 이름 · 주소 · 이용시간/휴무일/문의(관광공사 원문 그대로 — ADR-049, 없으면 숨김) · 소개
//  - 아래: 담을 날 + '일정에 추가' (장소 검색에서 들어왔을 때)
//          '일정에 담기' → 여행 · 날짜 고르는 시트 (지도 · 지역 상세에서 들어왔을 때 — MAP-03)
//  처음 여는 장소는 서버가 관광공사에서 상세를 받아 오느라 조금 걸릴 수 있음 (ADR-061)
//
import SwiftUI

struct PlaceDetailView: View {
    let placeId: Int64
    /// 목록에서 이미 아는 내용 — 상세를 받는 동안 먼저 보여줌
    var summary: PlaceSummary?
    /// 있으면 아래에 '일정에 추가'
    var picker: PlaceSearchModel?
    /// 장소 검색 밖(지도 · 지역 상세)에서 왔을 때 아래에 '일정에 담기' → 여행 · 날짜 고르는 시트
    var allowsAddToTrip = false

    @State private var detail: PlaceDetail?
    @State private var error: APIError?
    @State private var page = 0
    @State private var toast: EGToast?
    @State private var addingPlace: PlaceSummary?
    @Environment(\.dismiss) private var dismiss

    private var hasBottomBar: Bool { picker != nil || allowsAddToTrip }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    info
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                                .fill(Color.EG.background)
                        )
                        .padding(.top, -24)
                }
            }
            .ignoresSafeArea(edges: .top)
            .scrollBounceBehavior(.basedOnSize)

            if let picker, let place = detail?.summary ?? summary {
                addBar(picker, place)
            } else if allowsAddToTrip, let place = detail?.summary ?? summary {
                tripBar(place)
            }
        }
        .background(Color.EG.background)
        .overlay(alignment: .topLeading) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("뒤로")
            .padding(.leading, 16)
            .padding(.top, 4)
        }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: hasBottomBar ? 100 : 24)
        .sheet(item: $addingPlace) { place in
            AddToTripSheet(place: place) { text in toast = EGToast(text) }
        }
        .task { await load() }
    }

    // MARK: - 사진

    private var images: [URL] {
        if let urls = detail?.imageUrls, !urls.isEmpty { return urls }
        if let url = detail?.thumbnailUrl ?? summary?.thumbnailUrl { return [url] }
        return []
    }

    private var hero: some View {
        ZStack(alignment: .bottomTrailing) {
            if images.isEmpty {
                Rectangle().fill(Color.EG.surfaceMuted)
                    .overlay {
                        Image(systemName: "photo")
                            .font(.system(size: 40))
                            .foregroundStyle(Color.EG.lineDashed)
                    }
            } else {
                TabView(selection: $page) {
                    ForEach(Array(images.enumerated()), id: \.offset) { index, url in
                        AsyncImage(url: url) { phase in
                            if let image = phase.image {
                                image.resizable().scaledToFill()
                            } else {
                                Color.EG.surfaceMuted
                            }
                        }
                        .tag(index)
                        .clipped()
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                if images.count > 1 {
                    Text("\(page + 1) / \(images.count)")
                        .font(.egBody(12, .bold, relativeTo: .caption))
                        .foregroundStyle(Color.EG.textOnDark)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.black.opacity(0.6)))
                        .padding(.trailing, 16)
                        .padding(.bottom, 34)
                }
            }
        }
        .frame(height: 300)
        .clipped()
        .accessibilityElement()
        .accessibilityLabel(images.isEmpty ? "사진 없음" : "\(title) 사진 \(images.count)장")
    }

    // MARK: - 정보

    private var title: String { detail?.title ?? summary?.title ?? "" }

    private var info: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                let typeId = detail?.contentTypeId ?? summary?.contentTypeId
                if let category = PlaceCategory.name(for: typeId) {
                    EGTag(category, tone: PlaceCategory.tone(for: typeId), size: .medium)
                }
                Text(title)
                    .font(.egDisplay(28))
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
                if let addr = TourText.clean(detail?.addr) {
                    Text(addr)
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.textSecondary)
                        .textSelection(.enabled)
                }
            }

            if let detail {
                facts(detail)
                if let overview = TourText.clean(detail.overview) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("소개")
                            .font(.egBody(16, .bold))
                            .foregroundStyle(Color.EG.textBody)
                        Text(overview)
                            .font(.egBody(14))
                            .lineSpacing(5)
                            .foregroundStyle(Color.EG.textBody)
                    }
                }
                sourceNote
            } else if let error {
                EGBanner(.error,
                         title: error.code == .tourAPIUnavailable ? "관광 정보를 잠깐 불러올 수 없어요" : "장소 정보를 불러오지 못했어요",
                         error.code == .tourAPIUnavailable ? "한국관광공사 서비스가 응답하지 않아요. 잠시 후 다시 시도해 주세요." : error.userMessage)
                Button("다시 시도") { Task { await load() } }
                    .buttonStyle(.eg(.secondary, size: .small))
            } else {
                ProgressView()
                    .tint(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
    }

    /// 이용시간 · 휴무일 · 문의 — 값이 있는 것만
    @ViewBuilder
    private func facts(_ detail: PlaceDetail) -> some View {
        let rows: [(String, String)] = [
            ("이용시간", TourText.clean(detail.useTime)),
            ("휴무일", TourText.clean(detail.restDate)),
            ("문의", TourText.clean(detail.tel)),
        ].compactMap { label, value in value.map { (label, $0) } }

        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(Color.EG.lineSoft).frame(height: 1) }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(row.0)
                            .font(.egBody(13, .bold))
                            .foregroundStyle(Color.EG.textBody)
                            .frame(width: 56, alignment: .leading)
                        Text(row.1)
                            .font(.egBody(13))
                            .lineSpacing(3)
                            .foregroundStyle(Color.EG.textBody)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .egCard(.standard, padding: 14, radius: 18)
        }
    }

    private var sourceNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 15))
                .accessibilityHidden(true)
            Text("정보 출처: 한국관광공사 국문 관광정보 서비스")
                .font(.egCaptionSmall)
        }
        .foregroundStyle(Color.EG.textSecondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.EG.surfaceMuted))
    }

    // MARK: - 일정에 추가

    private func addBar(_ picker: PlaceSearchModel, _ place: PlaceSummary) -> some View {
        let picked = picker.isPicked(place.placeId)
        let busy = picker.pending.contains(place.placeId)
        return HStack(spacing: 10) {
            TripDayMenu(days: picker.trip.days, selection: Binding(get: { picker.selectedDay },
                                                                  set: { picker.selectedDay = $0 }))
            Button {
                Task {
                    let day = picker.selectedDay
                    if picked {
                        await picker.remove(place)
                        if !picker.isPicked(place.placeId) { toast = EGToast("\(day)일차에서 뺐어요") }
                    } else {
                        await picker.add(place)
                        if picker.isPicked(place.placeId) { toast = EGToast("\(day)일차에 담았어요") }
                    }
                }
            } label: {
                if busy {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Text(picked ? "✓ 담음 · 빼기" : "일정에 추가")
                }
            }
            .buttonStyle(.eg(picked ? .secondary : .primary, size: .large, fullWidth: true))
            .disabled(busy)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
        .onChange(of: picker.message) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            picker.message = nil
        }
    }

    /// 지도 · 지역 상세에서 왔을 때 — 여행과 날짜는 시트에서 골라요
    private func tripBar(_ place: PlaceSummary) -> some View {
        Button { addingPlace = place } label: {
            Label("일정에 담기", systemImage: "calendar.badge.plus")
        }
        .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
    }

    // MARK: - 불러오기

    private func load() async {
        error = nil
        do {
            detail = try await APIClient.shared.data(.place(id: placeId))
        } catch let apiError as APIError {
            if apiError.kind != .cancelled { error = apiError }
        } catch {}
    }
}
