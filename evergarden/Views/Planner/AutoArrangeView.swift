//
//  AutoArrangeView.swift
//  evergarden
//
//  AI 순서 정리 미리보기 · PLAN-09 — 디자인 캔버스 '3 플래너 › AiRoute'
//  - 위: 지금 순서(회색 점선)와 추천 순서(초록 실선)를 겹쳐 그린 지도 + 두 거리 비교
//  - 아래 시트: 손잡이 · 제목을 끌어 지도 위로 펼치거나 내릴 수 있어요 (ResizableMapSheet, 일정 상세와 같아요)
//    일자 탭 · 줄어드는 거리 · 추천 순서(원래 몇 번이었는지) · '그대로 둘게요' / '이 순서로 적용'
//  적용은 보고 있는 날만. 일정 상세로 돌아가 '되돌리기' 토스트를 보여줌
//
import MapKit
import SwiftUI

struct AutoArrangeView: View {
    /// 적용했을 때: (일자, 바꾸기 전 일정, 전 거리, 후 거리)
    var onApplied: (Int, TripDetail, Double, Double) -> Void = { _, _, _, _ in }

    @State private var model: AutoArrangeModel
    @State private var toast: EGToast?
    @State private var isApplying = false
    @Environment(\.dismiss) private var dismiss

    init(model: AutoArrangeModel, onApplied: @escaping (Int, TripDetail, Double, Double) -> Void = { _, _, _, _ in }) {
        _model = State(initialValue: model)
        self.onApplied = onApplied
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                EGLoadingView().egPixelBackground(.planner)
            case .failed:
                if let error = model.error {
                    EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
                        .egPixelBackground(.planner)
                }
            case .loaded:
                if let plan = model.currentPlan {
                    content(plan)
                } else {
                    EGEmptyStateView(title: "순서를 정리할 날이 없어요",
                                     message: "장소가 두 곳 이상 담긴 날에 쓸 수 있어요.") {
                        Button("일정으로 돌아가기") { dismiss() }
                            .buttonStyle(.eg(.secondary, size: .small))
                    }
                    .egPixelBackground(.planner)
                }
            }
        }
        .overlay(alignment: .topLeading) { topBar }
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 110)
        .task { if model.plans.isEmpty { await model.load() } }
    }

    private func content(_ plan: AutoArrangeModel.DayPlan) -> some View {
        ResizableMapSheet(
            defaultTop: 320,
            // 끝까지 펼쳐도 위 거리 비교 카드는 가리지 않게
            minTop: 76,
            // 접어도 제목 · 일자 탭 · 결과 · 버튼은 남아요 (목록만 줄어요)
            minSheetHeight: 340,
            contentMinHeight: 340,
            map: { coveredBottom in ArrangeMap(plan: plan, bottomInset: coveredBottom + 10) },
            overlay: { EmptyView() },
            sheet: { handle in sheet(plan, handle: handle) }
        )
        .background(Color.EG.background)
    }

    private var topBar: some View {
        HStack(alignment: .top) {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .bold))
            }
            .buttonStyle(.egIcon)
            .accessibilityLabel("일정으로 돌아가기")
            Spacer(minLength: 10)
            if model.phase == .loaded, let plan = model.currentPlan {
                legend(plan)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func legend(_ plan: AutoArrangeModel.DayPlan) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 1.5))
                    path.addLine(to: CGPoint(x: 22, y: 1.5))
                }
                .stroke(Color.EG.lineDashed, style: StrokeStyle(lineWidth: 3, dash: [4, 4]))
                .frame(width: 22, height: 3)
                Text("지금 순서")
                Spacer(minLength: 8)
                Text(GeoDistance.text(meters: plan.currentMeters))
                    .bold()
                    .strikethrough(plan.isBetter)
                    .foregroundStyle(Color.EG.textPlaceholder)
            }
            .font(.egBody(12, relativeTo: .caption))
            HStack(spacing: 8) {
                Rectangle().fill(Color.EG.green).frame(width: 22, height: 4)
                Text("AI 추천").font(.egBody(12, .bold, relativeTo: .caption))
                Spacer(minLength: 8)
                Text(GeoDistance.text(meters: plan.proposedMeters))
                    .font(.egDisplay(18, relativeTo: .headline))
            }
            .foregroundStyle(Color.EG.greenText)
        }
        .foregroundStyle(Color.EG.textBody)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 180)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surface.opacity(0.94)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 1.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("지금 순서 \(GeoDistance.text(meters: plan.currentMeters)), AI 추천 \(GeoDistance.text(meters: plan.proposedMeters))")
    }

    // MARK: - 아래 시트

    private func sheet(_ plan: AutoArrangeModel.DayPlan, handle: SheetDragHandle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color.EG.green)
                    .frame(width: 34, height: 34)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.EG.greenTint))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.EG.green, lineWidth: 2))
                    .accessibilityHidden(true)
                Text("AI 순서 정리")
                    .font(.egDisplay(24, relativeTo: .title2))
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Text("미리보기")
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.textSecondary)
            }
            .sheetDragHandle(handle)

            if model.plans.count > 1 { dayTabs }

            resultCard(plan)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(plan.proposed.enumerated()), id: \.offset) { index, place in
                        proposedRow(plan, index: index, place: place)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)

            Text("장소 좌표 사이의 직선 거리로 계산했어요. 실제 길 이동 거리와는 달라요.")
                .font(.egCaptionSmall)
                .foregroundStyle(Color.EG.textPlaceholder)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

            HStack(spacing: 10) {
                Button("그대로 둘게요") { dismiss() }
                    .buttonStyle(.eg(.secondary, size: .large, fullWidth: true))
                    .frame(maxWidth: .infinity)
                Button {
                    Task { await apply(plan) }
                } label: {
                    if isApplying {
                        ProgressView().tint(Color.EG.onButtonConfirm)
                    } else {
                        Text("이 순서로 적용")
                    }
                }
                .buttonStyle(.eg(.confirm, size: .large, fullWidth: true))
                .frame(maxWidth: .infinity)
                .disabled(!plan.isBetter || isApplying)
            }
        }
        .padding(.top, 16)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
        .plannerMapSheet()
    }

    private var dayTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.plans) { plan in
                    let selected = plan.id == model.currentPlan?.id
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { model.selectedDay = plan.id }
                    } label: {
                        Text("\(plan.day.dayNumber)일차 \(plan.day.date.monthDay)")
                            .font(.egDisplay(15, relativeTo: .subheadline))
                            .foregroundStyle(Color.EG.textTitle)
                            .padding(.horizontal, 14)
                            .frame(height: 38)
                            .background(Capsule().fill(selected ? Color.EG.buttonConfirm : Color.EG.surface))
                            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func resultCard(_ plan: AutoArrangeModel.DayPlan) -> some View {
        let saved = plan.currentMeters - plan.proposedMeters
        let percent = plan.currentMeters > 0 ? Int((saved / plan.currentMeters * 100).rounded()) : 0
        return HStack(spacing: 10) {
            Text(plan.isBetter ? "-\(GeoDistance.text(meters: saved))" : "0m")
                .font(.egDisplay(26, relativeTo: .title))
                .foregroundStyle(plan.isBetter ? Color.EG.green : Color.EG.textPlaceholder)
                .lineLimit(1)
                .fixedSize()
            Text(plan.isBetter
                 ? "이 순서로 바꾸면 총 이동이 \(GeoDistance.text(meters: plan.currentMeters))에서 \(GeoDistance.text(meters: plan.proposedMeters))로 \(percent)% 줄어요."
                 : "지금 순서가 이미 가장 짧아요. 바꿀 필요 없어요.")
                .font(.egBody(13))
                .foregroundStyle(Color.EG.textBody)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(plan.isBetter ? Color.EG.greenTint : Color.EG.surfaceSunken))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(plan.isBetter ? Color.EG.green : Color.EG.lineSoft, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private func proposedRow(_ plan: AutoArrangeModel.DayPlan, index: Int, place: PlaceSummary) -> some View {
        let original = plan.originalNumber(at: index)
        let same = original == index + 1
        return VStack(alignment: .leading, spacing: 0) {
            if index > 0 {
                Text("직선 \(GeoDistance.text(meters: GeoDistance.meters(plan.proposed[index - 1], place)))")
                    .font(.egBody(12, .bold, relativeTo: .caption))
                    .foregroundStyle(Color.EG.greenText)
                    .padding(.leading, 22)
                    .padding(.vertical, 2)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(Color.EG.buttonConfirm).frame(width: 3)
                    }
                    .padding(.leading, 15)
            }
            HStack(spacing: 12) {
                CoursePin(number: index + 1, fill: Color.EG.buttonConfirm, textColor: Color.EG.onButtonConfirm, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(place.title)
                        .font(.egBody(15, .bold))
                        .foregroundStyle(Color.EG.textTitle)
                        .lineLimit(1)
                    if let category = PlaceCategory.name(for: place.contentTypeId) {
                        Text(category)
                            .font(.egCaptionSmall)
                            .foregroundStyle(Color.EG.textSecondary)
                    }
                }
                Spacer(minLength: 0)
                if let original {
                    Text(same ? "그대로" : "원래 \(original)번")
                        .font(.egBody(11, .bold, relativeTo: .caption2))
                        .foregroundStyle(same ? Color.EG.textPlaceholder : Color.EG.warningText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(same ? Color.EG.surfaceSunken : Color.EG.warningTint))
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - 적용

    private func apply(_ plan: AutoArrangeModel.DayPlan) async {
        isApplying = true
        defer { isApplying = false }
        do {
            if let snapshot = try await model.detail.applyOrder(inDay: plan.day.dayNumber, tripPlaceIds: plan.proposedIds) {
                onApplied(plan.day.dayNumber, snapshot, plan.currentMeters, plan.proposedMeters)
                dismiss()
            } else {
                // 그사이 그날 장소가 바뀜 — 지금 일정으로 다시 계산
                toast = EGToast("그사이 장소가 바뀌어서 다시 계산했어요")
                await model.detail.load()
                await model.load()
            }
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast("순서를 바꾸지 못했어요. \(error.userMessage)") }
        } catch {}
    }
}

// MARK: - 지도

private struct ArrangeMap: View {
    let plan: AutoArrangeModel.DayPlan
    /// 시트가 처음 높이에서 가리는 아래쪽 — 경로가 시트 뒤에 숨지 않게
    let bottomInset: CGFloat
    @State private var position: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $position) {
            MapPolyline(coordinates: plan.current.map(\.place.coordinate))
                .stroke(Color.EG.lineDashed, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [4, 6]))
            MapPolyline(coordinates: plan.proposed.map(\.coordinate))
                .stroke(Color.EG.greenDeep.opacity(0.22), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            MapPolyline(coordinates: plan.proposed.map(\.coordinate))
                .stroke(Color.EG.green, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            ForEach(Array(plan.proposed.enumerated()), id: \.offset) { index, place in
                Annotation(place.title, coordinate: place.coordinate, anchor: .center) {
                    CoursePin(number: index + 1, fill: Color.EG.buttonConfirm, textColor: Color.EG.onButtonConfirm)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { }
        .safeAreaPadding(.top, 140)
        .safeAreaPadding(.bottom, bottomInset)
        .onAppear { reposition() }
        .onChange(of: plan.id) { _, _ in reposition() }
        .accessibilityLabel("\(plan.day.dayNumber)일차 AI 추천 순서 지도. 지금 \(GeoDistance.text(meters: plan.currentMeters)), 추천 \(GeoDistance.text(meters: plan.proposedMeters))")
    }

    private func reposition() {
        guard let rect = MKMapRect(covering: plan.proposed.map(\.coordinate)) else { return }
        withAnimation(.easeInOut(duration: 0.4)) { position = .rect(rect.padded(by: 0.2)) }
    }
}
