//
//  OnboardingView.swift
//  evergarden
//
//  온보딩 · ONB-01/02/03 — 디자인 캔버스 '1 인증 · 온보딩 › Onboarding'
//  - 닉네임: 한글·영문·숫자 1~20자, 중복 불가 (ADR-025 · ADR-053)
//  - '중복 확인'을 통과해야 입장할 수 있음. 글자를 바꾸면 확인이 풀림
//  - 중복 확인은 미리보기라 저장 때 409 NICKNAME_DUPLICATED가 올 수 있음 → 다시 '사용 중' 상태로 (ADR-069)
//  - 건너뛰기: 서버가 '여행자####' 닉네임을 정해 줌 (ADR-050). 고른 사진도 쓰지 않음
//  - 프로필 사진(선택): 고르면 동그라미에 미리 보여 주고, '정원 입장하기' 때 올려서
//    completeOnboarding(profileMediaId:)로 보냄 (ADR-068 · ProfilePhotoDraft)
//
import PhotosUI
import SwiftUI

struct OnboardingView: View {
    @Environment(AppSession.self) private var appSession

    @State private var nickname = ""
    @State private var check: NicknameCheck = .idle
    @State private var isSubmitting = false
    @State private var isSkipping = false
    @State private var toast: EGToast?
    @State private var photo = ProfilePhotoDraft()
    @State private var photoItem: PhotosPickerItem?
    @FocusState private var fieldFocused: Bool

    private enum NicknameCheck: Equatable {
        case idle, checking, available, taken
    }

    var body: some View {
        ZStack {
            Color.EG.green.ignoresSafeArea()

            // 아래쪽 정원 그림 — 화면 폭에 맞춰 바닥에 붙이고, 위쪽은 크림색 판(화면의 55%)이 덮음.
            // 높이로 채우면 정사각 그림이 화면 높이만큼 커져 가운데만 확대돼 보임
            // 빈 틀(Color.clear) 위에 얹어서 그림 크기가 화면 레이아웃을 넓히지 않게 함
            // 그림 높이 = 화면의 절반: 판의 둥근 아래 모서리(36)까지 덮어 초록 바탕이 비치지 않게.
            // (폭에 딱 맞추면 정사각 그림이 화면 폭만큼만 높아 모서리 옆이 비고, 화면 높이로 채우면 너무 확대됨)
            GeometryReader { screen in
                Image("login_garden_hero")
                    .resizable()
                    .interpolation(.none)
                    .scaledToFill()
                    .frame(width: screen.size.width, height: max(screen.size.width, screen.size.height * 0.5))
                    .clipped()
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            GeometryReader { proxy in
                VStack(spacing: 0) {
                    panel
                        // 판이 화면의 55%까지 내려오게 (내용이 더 길면 내용만큼).
                        // 이보다 짧으면 아래 정원 그림 위쪽 끝과 벌어져 초록 바탕이 비칠 수 있음
                        .frame(minHeight: proxy.size.height * 0.55, alignment: .top)
                        .background(panelBackground)
                    Spacer(minLength: 24)
                    bottomActions
                }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .egToast($toast, bottomInset: 24)
        .disabled(isSubmitting || isSkipping)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                do throws(ProfilePhotoDraft.Failure) {
                    try await photo.pick(item)
                } catch {
                    toast = EGToast(error.message)
                }
                photoItem = nil
            }
        }
    }

    // MARK: - 위: 크림색 판

    private var panel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                EGTag("처음 오셨네요", size: .medium)
                Spacer()
                Button {
                    Task { await skip() }
                } label: {
                    if isSkipping {
                        ProgressView().tint(Color.EG.textSecondary)
                    } else {
                        Text("건너뛰기")
                    }
                }
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.textSecondary)
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.plain)
            }

            Text("정원사님의 이름을\n알려주세요")
                .font(.egScreenTitle)
                .lineSpacing(4)
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 18) {
                avatar
                photoButton
            }

            nicknameField
        }
        .padding(.top, 8)
        .padding(.horizontal, 24)
        .padding(.bottom, 32)
    }

    private var panelBackground: some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36, style: .continuous)
            .fill(Color.EG.background)
            .ignoresSafeArea(edges: .top)
    }

    @ViewBuilder
    private var avatar: some View {
        if let image = photo.image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 92, height: 92)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 3))
                .accessibilityLabel("고른 프로필 사진")
        } else {
            fairyAvatar
                .overlay {
                    if photo.isLoading {
                        Circle().fill(.black.opacity(0.25))
                        ProgressView().tint(.white)
                    }
                }
        }
    }

    private var fairyAvatar: some View {
        Image("mascot_fairy")
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: 80)
            .offset(y: 14)
            .frame(width: 92, height: 92)
            .background(Circle().fill(Color.EG.surfaceMuted))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 3))
            .accessibilityLabel("기본 프로필 이미지")
    }

    /// 프로필 사진 선택 (선택) — 고르면 '사진 바꾸기'로
    private var photoButton: some View {
        PhotosPicker(selection: $photoItem, matching: .images, preferredItemEncoding: .current) {
            HStack(spacing: 8) {
                Image(systemName: "camera")
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityHidden(true)
                // 좁은 폰에서는 두 줄로 깨지지 않게 한 줄 안에서 글자를 조금 줄여요
                Text(photo.hasPhoto ? "사진 바꾸기" : "프로필 사진 선택 (선택)")
                    .font(.egBody(14, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
        }
        .buttonStyle(.eg(.secondary, size: .small))
        .disabled(photo.isLoading)
    }

    private var nicknameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("닉네임")
                .font(.egBody(15, .bold))
                .foregroundStyle(Color.EG.textBody)

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    TextField("닉네임", text: $nickname,
                              prompt: Text("예) 바다정원사").foregroundStyle(Color.EG.textPlaceholder))
                        .font(.egBody(16))
                        .foregroundStyle(Color.EG.textTitle)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($fieldFocused)
                        .onSubmit { Task { await checkNickname() } }
                        .onChange(of: nickname) { _, newValue in
                            if newValue.count > NicknameRule.maxLength {
                                nickname = String(newValue.prefix(NicknameRule.maxLength))
                            }
                            // 글자를 바꾸면 확인 결과가 풀림
                            check = .idle
                        }

                    Text("\(nickname.count)/\(NicknameRule.maxLength)")
                        .font(.egCaption)
                        .monospacedDigit()
                        .foregroundStyle(Color.EG.textSecondary)
                        .accessibilityLabel("\(NicknameRule.maxLength)자 중 \(nickname.count)자")
                }
                .padding(.horizontal, 16)
                .frame(height: 56)
                .background(Capsule().fill(Color.EG.surfaceMuted))
                .overlay(Capsule().strokeBorder(fieldBorder, lineWidth: 2))
                .contentShape(Capsule())
                .onTapGesture { fieldFocused = true }

                checkButton
            }

            Text(message.text)
                .font(.egBody(13, .medium, relativeTo: .subheadline))
                .foregroundStyle(message.color)
                .padding(.horizontal, 6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(message.isError ? "오류: \(message.text)" : message.text)
        }
    }

    @ViewBuilder
    private var checkButton: some View {
        if check == .available {
            Text("확인 완료")
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.greenText)
                .padding(.horizontal, 16)
                .frame(height: 56)
                .background(Capsule().fill(Color.EG.greenTint))
                .overlay(Capsule().strokeBorder(Color.EG.buttonConfirm, lineWidth: 2))
        } else {
            Button {
                Task { await checkNickname() }
            } label: {
                if check == .checking {
                    ProgressView().tint(Color.EG.onButtonConfirm)
                } else {
                    Text("중복 확인").font(.egBody(14, .bold))
                }
            }
            .buttonStyle(.eg(.confirm, size: .large))
            .disabled(!canCheck)
        }
    }

    // MARK: - 아래: 입장 버튼

    private var bottomActions: some View {
        VStack(spacing: 14) {
            Button {
                Task { await submit() }
            } label: {
                if isSubmitting {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Text("정원 입장하기")
                        .font(.egDisplay(22, relativeTo: .title2))
                }
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(check != .available || photo.isLoading)

            Text("건너뛰면 ‘여행자1234’ 같은 이름이 자동으로 정해져요.\n마이페이지에서 언제든 바꿀 수 있어요.")
                .font(.egCaption)
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.EG.textOnDark)
                // 뒤가 하늘 · 구름 그림이라 흰 글씨가 묻혀요 → 반투명 갈색 바탕을 깔아요
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.outline.opacity(0.6)))
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    // MARK: - 상태에 따른 모양

    private var isFormatValid: Bool { NicknameRule.isValid(nickname) }

    private var canCheck: Bool {
        isFormatValid && check == .idle
    }

    private var message: (text: String, color: Color, isError: Bool) {
        if !nickname.isEmpty && !isFormatValid {
            return ("한글·영문·숫자만 쓸 수 있어요 (공백·특수문자, 자음·모음 단독 불가)", .EG.errorEmphasis, true)
        }
        switch check {
        case .taken:
            return ("이미 사용 중인 닉네임이에요. 다른 이름을 입력해 주세요", .EG.errorEmphasis, true)
        case .available:
            return ("✓ 사용할 수 있는 닉네임이에요", .EG.green, false)
        case .idle, .checking:
            return ("한글·영문·숫자 1~20자. 다 쓰면 중복 확인을 눌러 주세요", .EG.textSecondary, false)
        }
    }

    private var fieldBorder: Color {
        if !nickname.isEmpty && !isFormatValid { return .EG.errorEmphasis }
        switch check {
        case .taken: return .EG.errorEmphasis
        case .available: return .EG.buttonConfirm
        case .idle, .checking: return .EG.lineMuted
        }
    }

    // MARK: - 동작

    private func checkNickname() async {
        guard canCheck else { return }
        let target = nickname
        check = .checking
        do {
            let result = try await APIClient.shared.data(.nicknameAvailability(target))
            // 확인하는 사이 글자를 바꿨으면 결과를 버림
            guard nickname == target else { return }
            check = result.available ? .available : .taken
        } catch let error as APIError {
            guard nickname == target else { return }
            check = .idle
            if error.kind != .cancelled { toast = EGToast(error.userMessage) }
        } catch {
            check = .idle
        }
    }

    private func submit() async {
        guard check == .available else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let mediaId = try await photo.upload()
            let profile = try await APIClient.shared.data(.completeOnboarding(nickname: nickname, profileMediaId: mediaId))
            appSession.didFinishOnboarding(profile)
        } catch let error as APIError {
            await handle(error)
        } catch let failure as ProfilePhotoDraft.Failure {
            toast = EGToast(failure.message)
        } catch {
            toast = EGToast(error.localizedDescription)
        }
    }

    private func skip() async {
        isSkipping = true
        defer { isSkipping = false }
        do {
            let profile = try await APIClient.shared.data(.skipOnboarding())
            appSession.didFinishOnboarding(profile)
        } catch let error as APIError {
            await handle(error)
        } catch {
            toast = EGToast(error.localizedDescription)
        }
    }

    private func handle(_ error: APIError) async {
        switch error.code {
        case .nicknameDuplicated:
            // 확인과 저장 사이에 다른 사람이 먼저 가져감
            check = .taken
        case .mediaNotFound, .notResourceOwner, .invalidMediaFormat:
            // 올린 사진을 서버가 못 쓰면 다음엔 새로 올림
            photo.forgetUpload()
            toast = EGToast("사진을 저장하지 못했어요. 다른 사진으로 다시 시도하거나 사진 없이 입장해 주세요.")
        case .onboardingAlreadyCompleted:
            // 다른 기기 등에서 이미 마침 → 내 정보를 다시 받아 그대로 입장
            if let profile = try? await APIClient.shared.data(.myProfile()) {
                appSession.didFinishOnboarding(profile)
            }
        default:
            if let reason = error.fieldErrors["nickname"] {
                toast = EGToast(reason)
            } else if error.kind != .cancelled {
                toast = EGToast(error.userMessage)
            }
        }
    }
}

#Preview("온보딩") {
    let _ = EGFont.registerAll()
    OnboardingView()
        .environment(AppSession())
}
