//
//  TripCreateView.swift
//  evergarden
//
//  새 일정 만들기 · PLAN-01 — 디자인 캔버스 '3 플래너 › TripCreate'
//  - 이름(1~60자) · 여행지(여러 곳) · 기간
//  - 끝나는 날이 시작일보다 빠르면 서버(INVALID_DATE_RANGE)까지 가지 않고 앱에서 막음
//  - 만들면 닫히고 바로 그 일정 상세로 들어감
//
import SwiftUI

struct TripCreateView: View {
    /// 자주 가는 곳 (예전 일정의 지역)
    var suggestions: [RegionSummary] = []
    var onCreated: (TripDetail) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var regions: [RegionSummary] = []
    @State private var startDate = DateOnly.today.startOfDay()
    @State private var endDate = DateOnly.today.startOfDay().addingTimeInterval(86_400)
    @State private var isSaving = false
    @State private var titleProblem: String?
    @State private var serverProblem: (title: String, message: String)?
    @State private var confirmClose = false

    private var client: APIClient = .shared

    init(suggestions: [RegionSummary] = [], onCreated: @escaping (TripDetail) -> Void) {
        self.suggestions = suggestions
        self.onCreated = onCreated
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                form
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .egPixelBackground(.planner)
        .egConfirm(isPresented: $confirmClose,
                   title: "만들던 일정을 닫을까요?",
                   message: "적은 내용은 저장되지 않아요.",
                   confirmTitle: "닫기") {
            dismiss()
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                if hasInput { confirmClose = true } else { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("닫기")
            .disabled(isSaving)

            Text("새 일정")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    // MARK: - 입력

    private var form: some View {
        VStack(alignment: .leading, spacing: 10) {
            EGTextField("이름", text: $title, placeholder: "예) 제주 겨울 여행",
                        message: titleProblem.map { .error($0) }, maxLength: 60)
                .onChange(of: title) { _, _ in titleProblem = nil }

            Text("여행지 \(Text("· 여러 곳 고를 수 있어요").font(.egCaptionSmall).foregroundStyle(Color.EG.textSecondary))")
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
                .padding(.top, 6)
            RegionPicker(selection: $regions, suggestions: suggestions)
                .onChange(of: regions) { _, _ in serverProblem = nil }

            Text("여행 기간")
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
                .padding(.top, 6)
            HStack(spacing: 8) {
                TripDateField(date: $startDate, invalid: false)
                Text("–").foregroundStyle(Color.EG.textSecondary)
                TripDateField(date: $endDate, invalid: isPeriodInvalid)
            }
            .onChange(of: startDate) { _, _ in serverProblem = nil }
            .onChange(of: endDate) { _, _ in serverProblem = nil }

            if let serverProblem {
                EGBanner(.error, title: serverProblem.title, serverProblem.message)
            } else if isPeriodInvalid {
                EGBanner(.error, title: "끝나는 날이 시작일보다 빨라요.", "날짜를 다시 골라 주세요.")
            } else {
                EGBanner(.success, TripCreateView.periodGuide(start: newStart, end: newEnd))
            }
        }
    }

    // MARK: - 아래 버튼

    private var footer: some View {
        VStack(spacing: 8) {
            if let missing = missingHint {
                Text(missing)
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.textSecondary)
            }
            Button {
                Task { await create() }
            } label: {
                if isSaving {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Text("일정 만들기")
                }
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(!canCreate || isSaving)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    // MARK: - 검사

    private var newStart: DateOnly { DateOnly(startDate) }
    private var newEnd: DateOnly { DateOnly(endDate) }
    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isPeriodInvalid: Bool { newEnd < newStart }
    private var hasInput: Bool { !trimmedTitle.isEmpty || !regions.isEmpty }

    private var canCreate: Bool {
        !trimmedTitle.isEmpty && !regions.isEmpty && !isPeriodInvalid
    }

    /// 버튼이 꺼진 이유
    private var missingHint: String? {
        switch (trimmedTitle.isEmpty, regions.isEmpty) {
        case (true, true): return "이름과 여행지를 정해 주세요"
        case (true, false): return "이름을 적어 주세요"
        case (false, true): return "여행지를 한 곳 이상 골라 주세요"
        default: return nil
        }
    }

    /// "2박 3일 · 1일차부터 3일차까지 장소를 담을 수 있어요" / "당일 · 1일차에 장소를 담을 수 있어요"
    static func periodGuide(start: DateOnly, end: DateOnly) -> String {
        let days = start.days(until: end) + 1
        let length = TripFormatting.length(start, end)
        return days <= 1
            ? "\(length) · 1일차에 장소를 담을 수 있어요"
            : "\(length) · 1일차부터 \(days)일차까지 장소를 담을 수 있어요"
    }

    // MARK: - 만들기

    private func create() async {
        isSaving = true
        defer { isSaving = false }
        let body = TripCreateBody(title: trimmedTitle, startDate: newStart, endDate: newEnd,
                                  regionCodes: regions.map(\.code))
        do {
            let detail = try await client.data(.createTrip(body))
            onCreated(detail)
            dismiss()
        } catch let error as APIError {
            switch error.code {
            case .invalidDateRange:
                serverProblem = ("끝나는 날이 시작일보다 빨라요.", "날짜를 다시 골라 주세요.")
            case .regionNotFound:
                serverProblem = ("고른 여행지 중 찾을 수 없는 곳이 있어요.", "여행지를 빼고 다시 골라 주세요.")
            default:
                if let reason = error.fieldErrors["title"] {
                    titleProblem = reason
                } else if error.kind != .cancelled {
                    serverProblem = ("일정을 만들지 못했어요.", error.userMessage)
                }
            }
        } catch {}
    }
}

// MARK: - 날짜 칸 (새 일정 · 일정 수정 같이 씀)

struct TripDateField: View {
    @Binding var date: Date
    var invalid = false

    var body: some View {
        DatePicker("", selection: $date, displayedComponents: .date)
            .labelsHidden()
            .datePickerStyle(.compact)
            .environment(\.locale, Locale(identifier: "ko_KR"))
            .environment(\.timeZone, APIDateCoding.timeZone)
            .tint(Color.EG.green)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(invalid ? Color.EG.errorInput : Color.EG.surfaceInput))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(invalid ? Color.EG.errorLine : Color.EG.outline, lineWidth: 2))
    }
}

#Preview("새 일정") {
    let _ = EGFont.registerAll()
    TripCreateView(suggestions: [RegionSummary(code: "26350", name: "해운대구", level: .sigungu)]) { _ in }
}
