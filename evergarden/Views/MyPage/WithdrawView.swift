//
//  WithdrawView.swift
//  evergarden
//
//  회원 탈퇴 (AUTH-04) — 디자인 캔버스 'Withdraw'
//  위: 뒤로 + 제목 → 내 정원 한 줄 → '탈퇴하면 이렇게 돼요' 5가지 → '위 내용을 모두 확인했어요'
//  아래: 그만두기 · 탈퇴하기 (확인에 체크해야 눌려요)
//  탈퇴하면 기기의 로그인을 지우고 로그인 화면으로 가요. 30일 안에는 같은 소셜 계정으로 복구 (ADR-054)
//
import SwiftUI

struct WithdrawView: View {
    let profile: MyProfile

    @State private var confirmed = false
    @State private var isWithdrawing = false
    @State private var toast: EGToast?
    @Environment(AppSession.self) private var appSession
    @Environment(\.dismiss) private var dismiss

    private static let consequences: [(text: AttributedString, isFinal: Bool)] = [
        (markdown("바로 로그아웃되고, 30일 동안은 **같은 소셜 계정으로 다시 로그인하면 복구**할 수 있어요."), false),
        (markdown("올린 게시물과 댓글은 남고 작성자가 \"**탈퇴한 사용자**\"로 보여요."), false),
        (markdown("내가 만든 공동 편집 아카이브는 **편집이 종료**되고, 참여자는 계속 보고 복제할 수 있어요."), false),
        (markdown("참여 중이던 남의 아카이브에서는 나가게 돼요."), false),
        (markdown("30일이 지나면 닉네임·프로필 사진이 지워지고 **더 이상 복구할 수 없어요.**"), true),
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    gardenSummary
                    Text("탈퇴하면 이렇게 돼요")
                        .font(.egBody(14, .bold))
                        .foregroundStyle(Color.EG.textBody)
                        .padding(.top, 6)
                        .accessibilityAddTraits(.isHeader)
                    consequenceList
                    confirmCheck
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            actions
        }
        .egPixelBackground(.my)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .disabled(isWithdrawing)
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

            Text("회원 탈퇴")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 내 정원

    private var gardenSummary: some View {
        HStack(spacing: 12) {
            Image("withdraw_sprout")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            Text(gardenText)
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textBody)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 2))
    }

    /// "**바다정원사**님의 정원에는 식물 14개가 자라고 있어요." — 아직 없으면 기록 개수로
    private var gardenText: AttributedString {
        var name = AttributedString(profile.nickname)
        name.font = .egBody(14, .bold)
        let plants = profile.stats?.gardenUnlockedCount ?? 0
        let archives = profile.stats?.archiveCount ?? 0
        let rest: String
        if plants > 0 {
            rest = "님의 정원에는 식물 \(plants)개가 자라고 있어요."
        } else if archives > 0 {
            rest = "님이 남긴 아카이브 \(archives)개가 정원에 있어요."
        } else {
            rest = "님의 정원이 첫 기록을 기다리고 있어요."
        }
        return name + AttributedString(rest)
    }

    // MARK: - 탈퇴하면

    private var consequenceList: some View {
        VStack(spacing: 0) {
            ForEach(Array(Self.consequences.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.egBody(12, .bold))
                        .foregroundStyle(Color.EG.textBody)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(item.isFinal ? Color(hex: "#FBE1DD") : Color.EG.surfaceSunken))
                        .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                        .accessibilityHidden(true)
                    Text(item.text)
                        .font(.egBody(13))
                        .foregroundStyle(Color.EG.textBody)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 10)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Color(hex: "#EADCCB")).frame(height: 1)
                }
            }
        }
    }

    private var confirmCheck: some View {
        Button {
            confirmed.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(.white)
                    .opacity(confirmed ? 1 : 0)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6).fill(confirmed ? Color(hex: "#E07A72") : .white))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.EG.outline, lineWidth: 2))
                Text("위 내용을 모두 확인했어요")
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color(hex: "#3B2A1E"))
            }
            .padding(.horizontal, 4)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(confirmed ? "선택됨" : "선택 안 됨")
    }

    // MARK: - 그만두기 · 탈퇴하기

    private var actions: some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                pill(Text("그만두기"), fill: Color.EG.surface, text: Color(hex: "#3B2A1E"))
            }
            .buttonStyle(PressDownButtonStyle())

            Button {
                Task { await withdraw() }
            } label: {
                pill(isWithdrawing ? AnyView(ProgressView().tint(.white)) : AnyView(Text("탈퇴하기")),
                     fill: Color(hex: "#E07A72"), text: .white)
                    .opacity(confirmed || isWithdrawing ? 1 : 0.45)
            }
            .buttonStyle(PressDownButtonStyle())
            .disabled(!confirmed)
            .accessibilityHint(confirmed ? "" : "위 내용을 확인했다고 체크해야 누를 수 있어요")
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func pill(_ content: some View, fill: Color, text: Color) -> some View {
        content
            .font(.egDisplay(19))
            .foregroundStyle(text)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(Capsule().fill(fill))
            .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
            .background(Capsule().fill(Color.EG.outline).offset(y: 4))
    }

    // MARK: - 동작

    private func withdraw() async {
        guard confirmed, !isWithdrawing else { return }
        isWithdrawing = true
        defer { isWithdrawing = false }
        do {
            // 성공하면 로그인 화면으로 바뀌어 이 화면은 사라져요
            try await appSession.withdraw()
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast(error.userMessage) }
        } catch {
            toast = EGToast("잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요.")
        }
    }

    private static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

/// 비활성일 때 시스템이 흐리게 덮지 않는 버튼 (디자인이 비활성 모양을 따로 정해서). 누르면 살짝 내려가요
private struct PressDownButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed ? 2 : 0)
            .contentShape(Rectangle())
    }
}
