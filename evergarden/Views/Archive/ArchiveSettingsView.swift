//
//  ArchiveSettingsView.swift
//  evergarden
//
//  아카이브 설정 — 디자인 캔버스 '4 아카이브 › ArchiveSettings'
//  이름 → 테마 → 디자인 → 연결된 여행 일정 → 저장 → 이 아카이브 삭제
//  - 디자인의 '대표 색상' 자리는 만들기 화면과 같은 테마별 디자인(표지 · 틀 · 테이프) 고르기예요.
//    서버엔 색이 따로 없고 designKey가 색과 그림을 정해요(ADR-071)
//  - 함께 만드는 사람에겐 일정 연결 · 삭제가 안 보여요 (만든 사람만)
//
import SwiftUI

struct ArchiveSettingsView: View {
    var onDeleted: () -> Void

    @State private var model: ArchiveSettingsModel
    @State private var designScrollID: String?
    @State private var confirmLeave = false
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    init(archive: ArchiveDetailModel, onDeleted: @escaping () -> Void) {
        _model = State(initialValue: ArchiveSettingsModel(archive: archive))
        self.onDeleted = onDeleted
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !model.canEditLook {
                        EGBanner(.warning, title: "공동 편집이 끝났어요", "이름 · 테마는 바꿀 수 없어요.")
                    }
                    EGTextField("이름", text: $model.title, placeholder: "예) 제주 겨울 귤밭",
                                message: model.titleProblem.map { .error($0) }, maxLength: 60)
                        .onChange(of: model.title) { _, _ in model.titleProblem = nil }
                        .disabled(!model.canEditLook)
                    themePicker
                    designPicker
                    if model.isOwner { tripSection }
                    if let problem = model.serverProblem {
                        EGBanner(.error, title: problem.title, problem.message)
                    }
                    actions
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .egPixelBackground(.archive)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await model.loadTrips() }
        .egConfirm(isPresented: $confirmLeave,
                   title: "저장하지 않고 나갈까요?",
                   message: "바꾼 내용은 사라져요.",
                   confirmTitle: "나가기") {
            dismiss()
        }
        .egConfirm(isPresented: $confirmDelete,
                   title: "이 아카이브를 삭제할까요?",
                   message: "사진 · 영상 · 캡션 · 스티커가 모두 사라지고 되돌릴 수 없어요. 연결된 일정은 남아요.",
                   confirmTitle: "삭제") {
            Task {
                if await model.delete() { onDeleted() }
            }
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                if model.hasChanges { confirmLeave = true } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")
            .disabled(model.isSaving || model.isDeleting)

            Text("아카이브 설정")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 테마 · 디자인

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.egLabel)
            .foregroundStyle(Color.EG.textBody)
    }

    private var themePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("테마")
            HStack(spacing: 6) {
                ForEach(ArchiveTheme.allCases) { option in
                    let selected = option == model.theme
                    Button {
                        endEditing()
                        model.selectTheme(option)
                    } label: {
                        Text(selected ? "✓ \(option.name)" : option.name)
                            .font(.egDisplay(option == .polaroid ? 14 : 15))
                            .foregroundStyle(Color.EG.textTitle)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.EG.surface))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(selected ? Color.EG.outline : Color.EG.lineMuted, lineWidth: selected ? 3 : 2))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(option.name)
                    .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                }
            }
            .disabled(!model.canEditLook)
            Text(model.theme != model.archive.theme
                 ? "저장하면 사진을 보던 순서대로 \(model.theme.name) 자리에 다시 놓아요. 사진과 캡션은 그대로예요."
                 : "테마를 바꿔도 사진과 캡션은 그대로예요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var designPicker: some View {
        let options = model.theme.designOptions
        return VStack(alignment: .leading, spacing: 8) {
            label(model.theme.designTitle)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(options) { option in
                        ArchiveDesignTile(option: option, selected: option.key == model.designKey) {
                            endEditing()
                            model.designKey = option.key
                        }
                        .id(option.key)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
            .scrollPosition(id: $designScrollID, anchor: .center)
            .padding(.horizontal, -20)
            .onAppear { designScrollID = model.designKey }
            .onChange(of: model.theme) { _, _ in designScrollID = model.designKey }
            .disabled(!model.canEditLook)
        }
    }

    // MARK: - 일정

    private var tripSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("연결된 여행 일정")
            if model.tripId != nil {
                linkedTrip
            } else {
                tripMenu {
                    HStack {
                        Text("+ 일정 연결하기")
                            .font(.egBody(14, .bold))
                            .foregroundStyle(Color.EG.textBody)
                        Spacer()
                        Text("연결 안 됨")
                            .font(.egBody(12))
                            .foregroundStyle(Color.EG.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 52)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.EG.lineDashed, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                    .contentShape(Rectangle())
                }
            }
            Text(model.tripsFailed ? "일정 목록을 불러오지 못했어요. 잠시 뒤 다시 들어와 주세요."
                                   : "연결을 바꾸거나 끊어도 일정과 아카이브 내용은 그대로 남아요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var linkedTrip: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.EG.green)
            tripMenu {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.selectedTrip?.title ?? "연결된 일정")
                        .font(.egBody(14, .bold))
                        .foregroundStyle(Color.EG.textTitle)
                        .lineLimit(1)
                    if let trip = model.selectedTrip {
                        Text(ArchiveCreateView.tripSubtitle(trip))
                            .font(.egBody(12))
                            .foregroundStyle(Color.EG.textSecondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityHint("다른 일정으로 바꿔요")
            Button("연결 해제") { model.tripId = nil }
                .font(.egBody(12, .bold))
                .foregroundStyle(Color.EG.textBody)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Capsule().fill(Color.EG.surface))
                .overlay(Capsule().stroke(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 3))
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceInput))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    /// 내 일정 고르기 — 다른 아카이브에 연결된 일정은 못 골라요
    private func tripMenu<Label: View>(@ViewBuilder label: () -> Label) -> some View {
        Menu {
            ForEach(model.trips) { trip in
                let available = model.isAvailable(trip)
                Button {
                    model.tripId = trip.tripId
                    model.serverProblem = nil
                } label: {
                    if trip.tripId == model.tripId {
                        SwiftUI.Label(trip.title, systemImage: "checkmark")
                    } else {
                        Text(trip.title)
                    }
                    Text(available ? ArchiveCreateView.tripSubtitle(trip) : "이미 다른 아카이브와 연결됨")
                }
                .disabled(!available)
            }
            if model.trips.isEmpty {
                Text(model.tripsFailed ? "일정 목록을 불러오지 못했어요" : "만든 일정이 없어요")
            }
        } label: {
            label()
        }
    }

    // MARK: - 저장 · 삭제

    private var actions: some View {
        VStack(spacing: 6) {
            Button {
                endEditing()
                Task {
                    if await model.save() { dismiss() }
                }
            } label: {
                if model.isSaving {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Text("저장")
                }
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(!model.canSave)
            .padding(.top, 4)

            if model.isOwner {
                Button {
                    confirmDelete = true
                } label: {
                    if model.isDeleting {
                        ProgressView().tint(Color(hex: "#B3261E"))
                    } else {
                        Text("이 아카이브 삭제")
                    }
                }
                .font(.egBody(14, .bold))
                .foregroundStyle(Color(hex: "#B3261E"))
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .buttonStyle(.plain)
                .disabled(model.isSaving || model.isDeleting)

                Text("삭제해도 연결된 일정은 남아요 · 공유한 게시물은 '원본 삭제됨'으로 남아요")
                    .font(.egBody(11))
                    .foregroundStyle(Color.EG.textPlaceholder)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
