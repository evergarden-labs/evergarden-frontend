//
//  ShareImportSheets.swift
//  evergarden
//
//  게시물 상세의 공유 카드에서 여는 가져오기 시트 — 디자인 캔버스 'SharedCourse' · 'SharedArchive' 아래 시트
//  - 코스: "언제 떠나세요?" 시작일 → 기간 미리보기 → 가져오기 (PLAN-12)
//  - 아카이브: "이 틀로 만들어요" 가져오는 것 · 빠지는 것 → 이름 → 만들기 (ARCH-16)
//  성공하면 시트를 닫고 onDone으로 만든 것을 넘겨요 (상세가 그 화면을 열어요)
//
import SwiftUI

// MARK: - 코스

struct CourseImportSheet: View {
    let course: SharedCourseSummary
    let onDone: (TripDetail) -> Void
    var onSourceGone: () -> Void = {}

    @State private var model: ShareImportModel
    @State private var startDate = Date()
    @Environment(\.dismiss) private var dismiss

    init(postId: Int64, course: SharedCourseSummary,
         onDone: @escaping (TripDetail) -> Void, onSourceGone: @escaping () -> Void = {}) {
        self.course = course
        self.onDone = onDone
        self.onSourceGone = onSourceGone
        _model = State(initialValue: ShareImportModel(postId: postId))
    }

    private var start: DateOnly { DateOnly(startDate) }
    private var end: DateOnly {
        ShareImportModel.endDate(start: start, courseStart: course.startDate, courseEnd: course.endDate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("시작일만 정하면 \(TripFormatting.length(course.startDate, course.endDate)) 일정이 맞춰져요.")
                .font(.egBody(13))
                .foregroundStyle(Color.EG.textSecondary)

            Text("여행 시작일")
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
            TripDateField(date: $startDate)

            Text("\(TripFormatting.period(start, end)) · \(course.placeCount)곳이 내 일정으로 복사돼요")
                .font(.egBody(13))
                .foregroundStyle(Color(hex: "#2F5A27"))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#E3F0DC")))

            Text("장소와 순서 · 메모가 복사되고, 원본은 바뀌지 않아요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)

            if let problem = model.problem {
                ImportProblem(text: problem)
            }

            Button {
                Task { await submit() }
            } label: {
                Text(model.isWorking ? "가져오는 중…" : "가져오기")
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(model.isWorking || model.sourceGone)
            .padding(.top, 4)
        }
        .onChange(of: model.sourceGone) { _, gone in
            if gone { onSourceGone() }
        }
    }

    private func submit() async {
        guard let trip = await model.importCourse(start: start) else { return }
        dismiss()
        onDone(trip)
    }
}

// MARK: - 아카이브

struct ArchiveImportSheet: View {
    let archive: SharedArchiveSummary
    let onDone: (ArchiveDetail) -> Void
    var onSourceGone: () -> Void = {}

    @State private var model: ShareImportModel
    @State private var title: String
    @Environment(\.dismiss) private var dismiss

    init(postId: Int64, archive: SharedArchiveSummary,
         onDone: @escaping (ArchiveDetail) -> Void, onSourceGone: @escaping () -> Void = {}) {
        self.archive = archive
        self.onDone = onDone
        self.onSourceGone = onSourceGone
        _model = State(initialValue: ShareImportModel(postId: postId))
        // 처음엔 원본 이름으로 채워 둬요 (그대로 만들어도 돼요)
        _title = State(initialValue: String(archive.title.prefix(ShareImportModel.maxTitleLength)))
    }

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var titleProblem: String? {
        if trimmed.isEmpty { return "이름을 써 주세요" }
        if trimmed.count > ShareImportModel.maxTitleLength { return "\(ShareImportModel.maxTitleLength)자까지 쓸 수 있어요" }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                checkRow("테마: \(archive.theme.name)", included: true)
                checkRow("사진 자리와 배치 · 스티커", included: true)
                checkRow("사진 · 영상 · 캡션", included: false)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surface))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.lineMuted, lineWidth: 1.5))

            EGTextField("내 아카이브 이름", text: $title, placeholder: "예) 나의 부산 여행",
                        message: trimmed.isEmpty ? nil : titleProblem.map { .error($0) },
                        maxLength: ShareImportModel.maxTitleLength)

            Text("빈 자리에 내 사진을 채워 넣으면 돼요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)

            if let problem = model.problem {
                ImportProblem(text: problem)
            }

            Button {
                Task { await submit() }
            } label: {
                Text(model.isWorking ? "만드는 중…" : "만들기")
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(model.isWorking || model.sourceGone || titleProblem != nil)
            .padding(.top, 4)
        }
        .onChange(of: model.sourceGone) { _, gone in
            if gone { onSourceGone() }
        }
    }

    private func checkRow(_ text: String, included: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: included ? "checkmark" : "xmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(included ? Color.EG.green : Color.EG.textSecondary)
                .frame(width: 16)
            Text(text)
                .font(.egBody(13))
                .foregroundStyle(included ? Color.EG.textBody : Color.EG.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(included ? "가져옴: \(text)" : "빠짐: \(text)")
    }

    private func submit() async {
        guard let archive = await model.importArchive(title: title) else { return }
        dismiss()
        onDone(archive)
    }
}

/// 시트 안 실패 안내 (분홍 상자)
private struct ImportProblem: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill")
            .font(.egBody(13))
            .foregroundStyle(Color.EG.textBody)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.errorTint))
    }
}
