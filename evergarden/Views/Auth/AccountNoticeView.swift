//
//  AccountNoticeView.swift
//  evergarden
//
//  계정 안내 · AUTH-05/06/07 — 디자인 캔버스 '1 인증 · 온보딩 › AuthNotice'
//  - 탈퇴 계정 복구 (30일 안): 같은 소셜 계정으로 다시 확인 → POST /auth/restore/{provider}
//  - 복구 기간 지남
//  - 차단 안내: 사유 · 차단 시점 · 해제될 때까지 (ADR-033)
//  - 세션 만료: 다시 로그인
//
//  ⚠️ 시안과 다른 점: 복구 기간이 지난 계정의 '새로 시작하기' 버튼은 넣지 않았습니다.
//     백엔드는 같은 소셜 계정으로 로그인하면 기존 탈퇴 계정을 찾아 계속 USER_WITHDRAWN으로 막기 때문에,
//     같은 계정으로는 새로 가입할 수 없습니다. 다른 소셜 계정으로 로그인하도록 안내합니다.
//
import SwiftUI

struct AccountNoticeView: View {
    let notice: AccountNotice

    @Environment(AppSession.self) private var appSession
    @State private var working: SocialProvider?
    @State private var toast: EGToast?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                card
                    .padding(.horizontal, 16)
                    .padding(.top, -34) // 남색 머리 위로 살짝 겹치게
                    .padding(.bottom, 24)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .egPixelBackground(.garden)
        .egToast($toast, bottomInset: 24)
    }

    // MARK: - 위: 남색 머리

    private var header: some View {
        VStack(spacing: 12) {
            Image("mascot_fairy")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 96)
                .accessibilityHidden(true)

            Text(content.title)
                .font(.egDisplay(27, relativeTo: .title))
                .foregroundStyle(Color.EG.textOnDark)
                .accessibilityAddTraits(.isHeader)

            Text(content.subtitle)
                .font(.egBodyRegular)
                .lineSpacing(5)
                .foregroundStyle(Color.EG.onNavySecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 30)
        .padding(.top, 34)
        .padding(.bottom, 70)
        .frame(maxWidth: .infinity)
        // 남색을 위로 길게 늘려 상태 표시줄 뒤와 당겨 내릴 때 위쪽까지 채움
        .background(alignment: .bottom) {
            Color.EG.navy.frame(height: 2000)
        }
    }

    // MARK: - 아래: 안내 카드

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(content.rows, id: \.label) { row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(row.label)
                        .foregroundStyle(Color.EG.textSecondary)
                    Spacer(minLength: 0)
                    Text(row.value)
                        .fontWeight(.bold)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(row.color)
                }
                .font(.egBodyRegular)
                .accessibilityElement(children: .combine)
            }

            if let note = content.note {
                Text(note.text)
                    .font(.egCaptionSmall)
                    .lineSpacing(4)
                    .foregroundStyle(note.isWarning ? Color.EG.errorText : Color.EG.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(note.isWarning ? Color.EG.errorTint : Color.EG.surfaceSunken)
                    )
            }

            actions
        }
        .padding(18)
        // 그림자는 배경 모양에만 (카드 전체에 주면 안쪽 글자·버튼마다 그림자가 번짐)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.EG.surface)
                .shadow(color: Color.EG.softShadow, radius: 10, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    @ViewBuilder
    private var actions: some View {
        switch notice {
        case .restorable(_, let provider):
            Button {
                Task { await restore(with: provider) }
            } label: {
                if working == provider {
                    ProgressView().tint(Color.EG.onButtonConfirm)
                } else {
                    Text("계정 복구하기")
                }
            }
            .buttonStyle(.eg(.confirm, size: .large, fullWidth: true))
            .disabled(working != nil)
            .padding(.top, 4)

        case .sessionExpired:
            VStack(spacing: 12) {
                ForEach(SocialProvider.allCases, id: \.self) { provider in
                    SocialLoginButton(provider: provider,
                                      title: "\(provider.displayName)로 계속하기",
                                      isLoading: working == provider) {
                        Task { await signIn(with: provider) }
                    }
                    .disabled(working != nil)
                }
            }
            .padding(.top, 4)

        case .restoreExpired, .blocked:
            EmptyView()
        }

        Button(content.secondaryTitle) {
            appSession.showLogin()
        }
        .font(.egBody(13, .bold, relativeTo: .subheadline))
        .foregroundStyle(Color.EG.textSecondary)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        .buttonStyle(.plain)
        .disabled(working != nil)
    }

    // MARK: - 동작

    private func restore(with provider: SocialProvider) async {
        working = provider
        defer { working = nil }
        do {
            let result = try await AuthService.restore(with: provider)
            appSession.didSignIn(result)
        } catch SocialLoginError.cancelled {
            // 창을 닫음
        } catch let error as APIError where error.code == .restorePeriodExpired {
            // 그사이 30일이 지남
            appSession.showNotice(.restoreExpired)
        } catch let error as APIError {
            if error.kind != .cancelled { toast = EGToast(error.userMessage) }
        } catch {
            toast = EGToast(error.localizedDescription)
        }
    }

    private func signIn(with provider: SocialProvider) async {
        working = provider
        defer { working = nil }
        if let message = await SocialSignInFlow.signIn(with: provider, appSession: appSession) {
            toast = EGToast(message)
        }
    }

    // MARK: - 상황별 문구

    private struct Row {
        let label: String
        let value: String
        let color: Color
    }

    private struct Content {
        let title: String
        let subtitle: String
        var rows: [Row] = []
        var note: (text: String, isWarning: Bool)?
        let secondaryTitle: String
    }

    private var content: Content {
        switch notice {
        case .restorable(let until, let provider):
            var rows: [Row] = []
            if let until {
                rows.append(Row(label: "복구 가능", value: Self.restorableText(until), color: .EG.green))
            }
            rows.append(Row(label: "확인할 계정", value: "\(provider.displayName) 계정", color: .EG.textTitle))
            return Content(
                title: "탈퇴한 계정이에요",
                subtitle: "30일 안이라 다시 되살릴 수 있어요.\n닉네임과 기록이 그대로 돌아와요.",
                rows: rows,
                note: ("종료된 공동 편집은 복구해도 다시 열리지 않아요.", false),
                secondaryTitle: "다른 계정으로 로그인"
            )

        case .restoreExpired:
            return Content(
                title: "복구 기간이 지났어요",
                subtitle: "탈퇴 후 30일이 지나\n이 계정은 더 이상 쓸 수 없어요.",
                note: ("남아 있던 기록은 오늘 밤 모두 지워져요. 내일부터는 같은 소셜 계정으로 새로 시작할 수 있지만, 예전 정원과 기록은 이어지지 않아요.", true),
                secondaryTitle: "로그인 화면으로"
            )

        case .blocked(let reason, let blockedAt):
            return Content(
                title: "이용이 제한된 계정이에요",
                subtitle: "운영 정책 위반으로\n서비스를 이용할 수 없어요.",
                rows: [
                    Row(label: "사유", value: reason ?? "운영 정책 위반", color: .EG.textTitle),
                    Row(label: "차단된 날", value: blockedAt.map { Self.dateTimeText($0) } ?? "-", color: .EG.textTitle),
                    Row(label: "기간", value: "해제될 때까지", color: .EG.errorEmphasis),
                ],
                secondaryTitle: "로그인 화면으로"
            )

        case .sessionExpired:
            return Content(
                title: "다시 로그인해 주세요",
                subtitle: "오래 쉬어서 로그인이 풀렸어요.\n다시 로그인하면 이어서 쓸 수 있어요.",
                secondaryTitle: "처음 화면으로"
            )
        }
    }

    // MARK: - 날짜 표시 (한국 시간)

    /// "2026.12.20까지 · 19일 남음"
    private static func restorableText(_ until: Date) -> String {
        let days = max(0, Int((until.timeIntervalSinceNow / 86_400).rounded(.up)))
        return "\(format(until, "yyyy.MM.dd"))까지 · \(days)일 남음"
    }

    /// "2026.11.18 14:20"
    private static func dateTimeText(_ date: Date) -> String {
        format(date, "yyyy.MM.dd HH:mm")
    }

    private static func format(_ date: Date, _ pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = APIDateCoding.timeZone
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }
}

#Preview("복구 가능") {
    let _ = EGFont.registerAll()
    AccountNoticeView(notice: .restorable(until: Date().addingTimeInterval(19 * 86_400), provider: .kakao))
        .environment(AppSession())
}

#Preview("복구 기간 지남") {
    let _ = EGFont.registerAll()
    AccountNoticeView(notice: .restoreExpired)
        .environment(AppSession())
}

#Preview("차단") {
    let _ = EGFont.registerAll()
    AccountNoticeView(notice: .blocked(reason: "스팸·광고 반복 게시", blockedAt: Date()))
        .environment(AppSession())
}

#Preview("세션 만료") {
    let _ = EGFont.registerAll()
    AccountNoticeView(notice: .sessionExpired)
        .environment(AppSession())
}
