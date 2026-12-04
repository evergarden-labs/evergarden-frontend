//
//  ProfileEditView.swift
//  evergarden
//
//  프로필 수정 (MY-02) — 디자인 캔버스 'ProfileEdit'
//  위: 뒤로 + 제목 → 프로필 사진 (사진 바꾸기) → 닉네임 + 중복 확인 → 규칙 안내 → 로그인 계정 (읽기 전용)
//  아래: 저장 (바뀐 게 있고, 닉네임은 그대로거나 확인을 통과했을 때만)
//  디자인의 '기본 이미지로'는 서버에 되돌리는 방법이 없어 빼 두었어요
//
import PhotosUI
import SwiftUI

struct ProfileEditView: View {
    @State private var model: ProfileEditModel
    @State private var photoItem: PhotosPickerItem?
    @State private var toast: EGToast?
    @FocusState private var fieldFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private let signInLabel: String?
    private let onSaved: (MyProfile) -> Void

    init(profile: MyProfile, signInLabel: String?, onSaved: @escaping (MyProfile) -> Void) {
        _model = State(initialValue: ProfileEditModel(profile: profile))
        self.signInLabel = signInLabel
        self.onSaved = onSaved
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    photoSection
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                        .padding(.bottom, 28)
                    nicknameSection
                    ruleBox
                        .padding(.top, 14)
                    if let signInLabel {
                        accountSection(signInLabel)
                            .padding(.top, 24)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            saveButton
        }
        .egPixelBackground(.my)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .disabled(model.isSaving)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                await model.pick(item)
                photoItem = nil
            }
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast, bottomInset: 96)
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")

            Text("프로필 수정")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 사진

    private var photoSection: some View {
        VStack(spacing: 12) {
            PhotosPicker(selection: $photoItem, matching: .images, preferredItemEncoding: .current) {
                avatar
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Color.EG.textBody)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Color(hex: "#F4A9A3")))
                            .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                            .offset(x: 2, y: 2)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("프로필 사진 바꾸기")

            PhotosPicker(selection: $photoItem, matching: .images, preferredItemEncoding: .current) {
                Text("사진 바꾸기")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.green)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var avatar: some View {
        if let image = model.pickedImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 112, height: 112)
                .background(Circle().fill(Color.EG.greenTint))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 3))
        } else {
            MyProfileImage(url: model.original.profileImageUrl, size: 112)
                .overlay {
                    if model.isLoadingPhoto {
                        Circle().fill(.black.opacity(0.25))
                        ProgressView().tint(.white)
                    }
                }
        }
    }

    // MARK: - 닉네임

    private var nicknameSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("닉네임")
                .font(.egBody(13, .bold))
                .foregroundStyle(Color.EG.textBody)

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    TextField("닉네임", text: $model.nickname)
                        .font(.egBody(15))
                        .foregroundStyle(Color.EG.textBody)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($fieldFocused)
                        .onSubmit { Task { await model.checkNickname() } }

                    Text("\(model.nickname.count)/\(NicknameRule.maxLength)")
                        .font(.egBody(12))
                        .monospacedDigit()
                        .foregroundStyle(Color(hex: "#8C7360"))
                        .accessibilityLabel("\(NicknameRule.maxLength)자 중 \(model.nickname.count)자")
                }
                .padding(.horizontal, 14)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(fieldBorder, lineWidth: 2))
                .contentShape(Rectangle())
                .onTapGesture { fieldFocused = true }

                checkButton
            }

            Text(status.text)
                .font(.egBody(12, .bold))
                .foregroundStyle(status.color)
                .padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(status.isError ? "오류: \(status.text)" : status.text)
        }
    }

    @ViewBuilder
    private var checkButton: some View {
        if model.check == .available {
            // 눌리는 버튼이 아니라 결과 표시 (비활성 버튼처럼 흐려지지 않게)
            checkLabel(Text("확인 완료"), text: .EG.greenText, fill: .EG.greenTint, border: .EG.buttonConfirm)
        } else {
            let enabled = model.canCheck
            Button {
                Task { await model.checkNickname() }
            } label: {
                checkLabel(model.check == .checking ? AnyView(ProgressView().tint(Color.EG.textBody))
                                                    : AnyView(Text("중복 확인")),
                           text: enabled ? .EG.textBody : Color(hex: "#A8927C"),
                           fill: enabled ? .EG.buttonConfirm : Color(hex: "#EADCCB"),
                           border: enabled ? .EG.outline : .EG.lineMuted)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.EG.outline).offset(y: enabled ? 3 : 0))
            }
            .buttonStyle(UndimmedButtonStyle())
            .disabled(!enabled)
        }
    }

    private func checkLabel(_ content: some View, text: Color, fill: Color, border: Color) -> some View {
        content
            .font(.egBody(13, .bold))
            .foregroundStyle(text)
            .padding(.horizontal, 14)
            .frame(height: 50)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(border, lineWidth: 2))
    }

    private var status: (text: String, color: Color, isError: Bool) {
        if !model.nickname.isEmpty && !model.isFormatValid {
            return ("✕ 한글·영문·숫자만 쓸 수 있어요", .EG.errorEmphasis, true)
        }
        switch model.check {
        case .unchanged:
            return ("지금 쓰고 있는 닉네임이에요", .EG.textSecondary, false)
        case .needsCheck, .checking:
            if model.nickname.isEmpty { return ("닉네임을 입력해 주세요", .EG.textSecondary, false) }
            return ("닉네임이 바뀌었어요. 중복 확인을 눌러 주세요", .EG.textSecondary, false)
        case .available:
            return ("✓ 사용할 수 있는 닉네임이에요", .EG.green, false)
        case .taken:
            return ("✕ 이미 쓰이고 있는 닉네임이에요", .EG.errorEmphasis, true)
        }
    }

    private var fieldBorder: Color {
        if !model.nickname.isEmpty && !model.isFormatValid { return .EG.badge }
        switch model.check {
        case .available: return .EG.buttonConfirm
        case .taken: return .EG.badge
        default: return .EG.outline
        }
    }

    private var ruleBox: some View {
        Text("한글·영문·숫자만, 1~20자. 다른 사람이 쓰고 있는 닉네임은 쓸 수 없어요. 바꾼 닉네임은 중복 확인을 해야 저장할 수 있어요.")
            .font(.egBody(12))
            .foregroundStyle(Color.EG.textSecondary)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.EG.surfaceSunken))
    }

    // MARK: - 로그인 계정

    private func accountSection(_ label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("로그인 계정")
                .font(.egBody(13, .bold))
                .foregroundStyle(Color.EG.textBody)
            Text("\(label) 중")
                .font(.egBody(15))
                .foregroundStyle(Color.EG.textSecondary)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#F7F0E4")))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color(hex: "#E2D3C1"), lineWidth: 2))
        }
    }

    // MARK: - 저장

    private var saveButton: some View {
        let enabled = model.canSave
        return Button {
            Task {
                if let profile = await model.save() {
                    onSaved(profile)
                    dismiss()
                }
            }
        } label: {
            Group {
                if model.isSaving {
                    ProgressView().tint(Color.EG.textBody)
                } else {
                    Text("저장")
                }
            }
            .font(.egDisplay(19))
            .foregroundStyle(enabled ? Color.EG.textBody : Color(hex: "#A8927C"))
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Capsule().fill(enabled || model.isSaving ? Color(hex: "#F4A9A3") : Color(hex: "#E8D9C7")))
            .overlay(Capsule().strokeBorder(enabled || model.isSaving ? Color.EG.outline : Color(hex: "#C9B49B"),
                                            lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: enabled ? 4 : 0))
        }
        .buttonStyle(UndimmedButtonStyle())
        .disabled(!enabled)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}

/// 비활성일 때 시스템이 흐리게 덮지 않는 버튼 — 디자인이 비활성 색을 따로 정해 둬서.
/// 누르면 아래 그림자 높이만큼 살짝 내려가요
private struct UndimmedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 2 : 0)
            .contentShape(Rectangle())
    }
}
