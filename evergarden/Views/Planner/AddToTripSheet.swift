//
//  AddToTripSheet.swift
//  evergarden
//
//  장소를 내 일정에 담는 시트 (MAP-03 · PLAN-02) — 지역 상세 '+ 추가' · 장소 상세 '일정에 담기'
//  - 위: '일정에 담기' · 장소 이름 · 닫기
//  - 어느 여행에? 다가오는 · 진행 중 여행 카드(이 지역 여행은 '이 지역' 표시) · '+ 새 여행 만들기'
//  - 며칠째에? 날짜 칩(이미 담긴 날은 '✓ 담음'으로 막아요)
//  - 아래: 'n일차에 담기' → 닫히고 부른 화면이 토스트로 알려요
//
import SwiftUI

struct AddToTripSheet: View {
    /// 담았을 때 보여 줄 말 ("‘부산 여행’ 2일차에 담았어요")
    var onAdded: (String) -> Void

    @State private var model: AddToTripModel
    @State private var showCreate = false
    @State private var toast: EGToast?
    @Environment(\.dismiss) private var dismiss

    init(place: PlaceSummary, onAdded: @escaping (String) -> Void) {
        _model = State(initialValue: AddToTripModel(place: place))
        self.onAdded = onAdded
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(Color.EG.lineSoft).frame(height: 2)
            Group {
                switch model.phase {
                case .loading:
                    EGLoadingView()
                case .failed:
                    if let error = model.error {
                        EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
                            .padding(20)
                    }
                case .loaded:
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            tripSection
                            if model.selectedTripId != nil { daySection }
                        }
                        .padding(16)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.phase == .loaded, !model.trips.isEmpty { footer }
        }
        .background(Color.EG.background.ignoresSafeArea())
        .egToast($toast, bottomInset: 100)
        .task { await model.load() }
        .onChange(of: model.message) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.message = nil
        }
        .fullScreenCover(isPresented: $showCreate) {
            TripCreateView(suggestions: suggestions) { detail in
                model.created(detail)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// 새 여행 만들 때 여행지 추천 — 이 장소의 시/도와 시군구
    private var suggestions: [RegionSummary] {
        var regions = [model.place.region]
        if model.place.region.level == .sigungu, let parent = RegionCatalog.shared.parent(of: model.place.region) {
            regions.insert(RegionSummary(code: parent.code, name: parent.name, level: .sido), at: 0)
        }
        return regions
    }

    // MARK: - 머리

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("일정에 담기")
                    .font(.egDisplay(22))
                    .foregroundStyle(Color.EG.textTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(model.place.title)
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("닫기")
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 12)
    }

    // MARK: - 여행

    private var tripSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("어느 여행에 담을까요?")
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.textBody)
            if model.trips.isEmpty {
                Text("다가오는 여행이 없어요. 새 여행을 만들어 담아 보세요.")
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textSecondary)
            }
            ForEach(model.trips) { trip in
                tripCard(trip)
            }
            Button { showCreate = true } label: {
                Label("새 여행 만들기", systemImage: "plus")
            }
            .buttonStyle(.eg(model.trips.isEmpty ? .primary : .secondary, size: .medium, fullWidth: true))
        }
    }

    private func tripCard(_ trip: TripSummary) -> some View {
        let selected = trip.tripId == model.selectedTripId
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let regions = trip.regions.map { RegionCatalog.shared.displayName($0) }.joined(separator: " · ")
        return Button { Task { await model.select(trip.tripId) } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(trip.title)
                            .font(.egBody(15, .bold))
                            .foregroundStyle(Color.EG.textTitle)
                            .lineLimit(1)
                        if model.passesHere(trip) {
                            EGTag("이 지역", tone: .green)
                        }
                    }
                    Text("\(TripFormatting.period(trip.startDate, trip.endDate)) · \(TripFormatting.length(trip.startDate, trip.endDate))")
                        .font(.egCaptionSmall)
                        .foregroundStyle(Color.EG.textSecondary)
                    if !regions.isEmpty {
                        Text(regions)
                            .font(.egCaptionSmall)
                            .foregroundStyle(Color.EG.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let dday = TripFormatting.dday(start: trip.startDate, status: trip.status) {
                    Text(dday)
                        .font(.egBody(12, .bold))
                        .foregroundStyle(Color.EG.greenText)
                }
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(selected ? Color.EG.green : Color.EG.lineMuted)
            }
            .padding(12)
            .background(shape.fill(Color.EG.surface))
            .overlay(shape.strokeBorder(selected ? Color.EG.green : Color.EG.lineSoft, lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(model.isSaving)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: - 날짜

    @ViewBuilder
    private var daySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("며칠째에 담을까요?")
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.textBody)
            if let detail = model.detail {
                EGFlowRow(spacing: 6) {
                    ForEach(detail.days) { day in
                        dayChip(day)
                    }
                }
            } else if model.loadingDetail {
                ProgressView()
                    .tint(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
        }
    }

    private func dayChip(_ day: TripDay) -> some View {
        let done = model.alreadyIn(day: day)
        let selected = model.selectedDay == day.dayNumber
        let title = done ? "\(day.dayNumber)일차 ✓ 담음" : "\(day.dayNumber)일차 · \(day.date.monthDay)"
        return EGChip(title, style: selected && !done ? .filterOn : .filterOff) {
            model.selectedDay = day.dayNumber
        }
        .disabled(done || model.isSaving)
        .opacity(done ? 0.55 : 1)
        .accessibilityLabel(done ? "\(day.dayNumber)일차, 이미 담음" : "\(day.dayNumber)일차, \(day.date.monthDay)")
    }

    // MARK: - 아래

    private var footer: some View {
        Button {
            Task {
                if let text = await model.save() {
                    onAdded(text)
                    dismiss()
                }
            }
        } label: {
            if model.isSaving {
                ProgressView().tint(Color.EG.textTitle)
            } else {
                Text(model.selectedDay.map { "\($0)일차에 담기" } ?? "여행과 날짜를 골라 주세요")
            }
        }
        .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
        .disabled(!model.canSave)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
    }
}
