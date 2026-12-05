//
//  PostEditView.swift
//  evergarden
//
//  게시물 수정 (COMM-05) — 본문만 고쳐요
//  공유한 코스 · 아카이브와 지역은 바꿀 수 없어요 (ADR-045). 잘못 올렸으면 지우고 다시 올려요
//  고친 내용이 있는데 뒤로 가면 버릴지 먼저 물어요
//
import SwiftUI

struct PostEditView: View {
    let original: String
    /// 실패하면 던져요
    let save: (String) async throws -> Void
    let onSaved: () -> Void

    @State private var text: String
    @State private var isSaving = false
    @State private var askDiscard = false
    @State private var toast: EGToast?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    private let maxLength = PostDetailModel.maxContentLength

    init(original: String, save: @escaping (String) async throws -> Void, onSaved: @escaping () -> Void) {
        self.original = original
        self.save = save
        self.onSaved = onSaved
        _text = State(initialValue: original)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isChanged: Bool { trimmed != original.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isOver: Bool { text.count > maxLength }
    private var canSave: Bool { isChanged && !trimmed.isEmpty && !isOver && !isSaving }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    editor
                    counter
                    EGBanner(.info, "공유한 코스 · 아카이브와 지역은 바꿀 수 없어요. 잘못 올렸다면 지우고 다시 올려 주세요.")
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            Button {
                Task { await submit() }
            } label: {
                if isSaving {
                    ProgressView().tint(Color.EG.onButtonDisabled)
                } else {
                    Text("저장")
                }
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(!canSave)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .egPixelBackground(.community)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 96)
        .egConfirm(isPresented: $askDiscard,
                   title: "고친 내용을 버릴까요?",
                   message: "저장하지 않고 나가면 고친 내용이 사라져요.",
                   confirmTitle: "버리기") {
            dismiss()
        }
        .onAppear { focused = true }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                if isChanged { askDiscard = true } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")

            Text("게시물 수정")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var editor: some View {
        TextField("한마디", text: $text,
                  prompt: Text("여행 이야기를 들려주세요").foregroundStyle(Color.EG.textPlaceholder),
                  axis: .vertical)
            .font(.egBody(15))
            .foregroundStyle(Color.EG.textBody)
            .lineSpacing(5)
            .lineLimit(8...)
            .focused($focused)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surfaceInput))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isOver ? Color.EG.errorLine : (focused ? Color.EG.outline : Color.EG.lineMuted), lineWidth: 2))
            .accessibilityLabel("게시물 본문")
    }

    private var counter: some View {
        HStack {
            if isOver {
                Text("\(maxLength)자까지 쓸 수 있어요")
                    .foregroundStyle(Color.EG.errorText)
            }
            Spacer()
            Text("\(text.count)/\(maxLength)")
                .foregroundStyle(isOver ? Color.EG.errorText : Color.EG.textSecondary)
                .monospacedDigit()
        }
        .font(.egCaption)
    }

    private func submit() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await save(trimmed)
            onSaved()
            dismiss()
        } catch let error as APIError {
            if error.kind != .cancelled {
                toast = EGToast(error.code == .notResourceOwner ? "내 게시물만 고칠 수 있어요." : error.userMessage)
            }
        } catch {
            toast = EGToast("잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요.")
        }
    }
}
