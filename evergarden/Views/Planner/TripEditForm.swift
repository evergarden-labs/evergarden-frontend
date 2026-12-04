//
//  TripEditForm.swift
//  evergarden
//
//  일정 수정 시트 내용 · PLAN-04 / PLAN-05 — 시안 PlannerDetail의 '일정 수정'
//  - 이름(1~60자) · 기간 · 여행지(빼기만. 추가는 지역 목록 API가 생기면) · 저장 · 일정 삭제
//  - 기간을 줄여 장소가 담긴 날이 빠지면 앱에서 미리 막고 이유를 보여줌 (ADR-041)
//    그래도 서버가 409 TRIP_DAYS_HAVE_PLACES를 주면 같은 방식으로 안내
//
import SwiftUI

struct TripEditForm: View {
    let trip: TripDetail
    let model: TripDetailModel
    var onSaved: () -> Void
    var onRequestDelete: () -> Void

    @State private var title: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var regions: [RegionSummary]
    @State private var isSaving = false
    /// 서버가 거절했을 때 보여줄 문구
    @State private var serverProblem: Problem?
    @State private var titleProblem: String?

    init(trip: TripDetail, model: TripDetailModel, onSaved: @escaping () -> Void, onRequestDelete: @escaping () -> Void) {
        self.trip = trip
        self.model = model
        self.onSaved = onSaved
        self.onRequestDelete = onRequestDelete
        _title = State(initialValue: trip.title)
        _startDate = State(initialValue: trip.startDate.startOfDay())
        _endDate = State(initialValue: trip.endDate.startOfDay())
        _regions = State(initialValue: trip.regions)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EGTextField("이름", text: $title, placeholder: "여행 이름",
                        message: titleProblem.map { .error($0) }, maxLength: 60)
                .onChange(of: title) { _, _ in titleProblem = nil }

            Text("여행 기간")
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
            HStack(spacing: 8) {
                dateField($startDate, invalid: false)
                Text("–").foregroundStyle(Color.EG.textSecondary)
                dateField($endDate, invalid: periodProblem != nil)
            }
            .padding(.top, -6)

            if let problem = periodProblem ?? serverProblem {
                EGBanner(.error, title: problem.title, problem.message)
            } else {
                Text("장소가 담긴 날은 기간에서 뺄 수 없어요.")
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.textSecondary)
            }

            Text("여행지")
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
            HStack(spacing: 6) {
                ForEach(regions) { region in
                    if regions.count > 1 {
                        EGChip(region.name, onRemove: {
                            regions.removeAll { $0.id == region.id }
                        })
                    } else {
                        // 여행지는 1곳 이상이어야 해서 마지막 하나는 뺄 수 없음
                        EGChip(region.name)
                    }
                }
            }
            .padding(.top, -6)
            // TODO: GET /regions가 생기면 '+ 여행지'로 추가 (백엔드 요청 문서 참고)
            Text("여행지 추가는 지역 목록이 준비되면 할 수 있어요.")
                .font(.egCaptionSmall)
                .foregroundStyle(Color.EG.textSecondary)

            Button {
                Task { await save() }
            } label: {
                if isSaving {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Text("저장")
                }
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(!canSave || isSaving)
            .padding(.top, 4)

            Button("이 일정 삭제", action: onRequestDelete)
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.errorEmphasis)
                .frame(maxWidth: .infinity, minHeight: 40)
                .buttonStyle(.plain)
                .disabled(isSaving)
        }
        .onChange(of: startDate) { _, _ in serverProblem = nil }
        .onChange(of: endDate) { _, _ in serverProblem = nil }
    }

    // MARK: - 날짜 칸

    private func dateField(_ date: Binding<Date>, invalid: Bool) -> some View {
        DatePicker("", selection: date, displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.compact)
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .environment(\.timeZone, APIDateCoding.timeZone)
            .tint(Color.EG.green)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(invalid ? Color.EG.errorInput : Color.EG.surfaceInput))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(invalid ? Color.EG.errorLine : Color.EG.outline, lineWidth: 2))
    }

    // MARK: - 검사

    private var newStart: DateOnly { DateOnly(startDate) }
    private var newEnd: DateOnly { DateOnly(endDate) }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private struct Problem { let title: String; let message: String }

    /// 앱에서 미리 알 수 있는 기간 문제
    private var periodProblem: Problem? {
        if newEnd < newStart {
            return Problem(title: "끝나는 날이 시작일보다 빨라요.", message: "날짜를 다시 골라 주세요.")
        }
        let displaced = trip.displacedDays(newStart: newStart, newEnd: newEnd)
        if !displaced.isEmpty {
            return Self.displacedProblem(displaced)
        }
        return nil
    }

    private static func displacedProblem(_ days: [(dayNumber: Int, placeCount: Int)]) -> Problem {
        let list = days.map { "\($0.dayNumber)일차에 장소 \($0.placeCount)곳" }.joined(separator: ", ")
        let dayNames = days.map { "\($0.dayNumber)일차" }.joined(separator: "·")
        return Problem(title: "\(list)이 있어서 기간을 줄일 수 없어요.",
                       message: "먼저 \(dayNames) 장소를 다른 날로 옮기거나 빼 주세요.")
    }

    private var hasChanges: Bool {
        trimmedTitle != trip.title || newStart != trip.startDate || newEnd != trip.endDate
            || regions.map(\.code) != trip.regions.map(\.code)
    }

    private var canSave: Bool {
        !trimmedTitle.isEmpty && periodProblem == nil && !regions.isEmpty && hasChanges
    }

    // MARK: - 저장

    private func save() async {
        var body = TripUpdateBody()
        if trimmedTitle != trip.title { body.title = trimmedTitle }
        if newStart != trip.startDate { body.startDate = newStart }
        if newEnd != trip.endDate { body.endDate = newEnd }
        if regions.map(\.code) != trip.regions.map(\.code) { body.regionCodes = regions.map(\.code) }

        isSaving = true
        defer { isSaving = false }
        do {
            try await model.update(body)
            onSaved()
        } catch let error as APIError {
            switch error.code {
            case .tripDaysHavePlaces:
                let days = error.serverError?.details(as: DisplacedDays.self)?.displacedDays ?? []
                let problem = days.isEmpty
                    ? Problem(title: "장소가 담긴 날이 있어서 기간을 줄일 수 없어요.", message: "먼저 그날 장소를 옮기거나 빼 주세요.")
                    : Self.displacedProblem(days.map { ($0.dayNumber, $0.placeCount) })
                serverProblem = problem
            case .invalidDateRange:
                serverProblem = Problem(title: "끝나는 날이 시작일보다 빨라요.", message: "날짜를 다시 골라 주세요.")
            default:
                if let reason = error.fieldErrors["title"] {
                    titleProblem = reason
                } else if error.kind != .cancelled {
                    serverProblem = Problem(title: "저장하지 못했어요.", message: error.userMessage)
                }
            }
        } catch {}
    }
}
