//
//  WarningNoticeSheet.swift
//  evergarden
//
//  경고 안내 (NOTI-05) — 알림 화면에서 '경고 안내' 알림을 누르면 아래에서 올라와요
//  - 사유: 알림 내용 그대로 (자동 경고면 "누적된 신고로…", 관리자 경고면 관리자가 적은 사유)
//  - 받은 날 · 차단 기준(유효 신고 3회, ADR-033)
//  - 카드 모양은 계정 안내(AccountNoticeView)와 같아요
//
//  ⚠️ 시안에는 '누적 N회'가 있지만, 앱에서 내 누적 신고 수를 받을 API가 없어 빼 두었어요
//
import SwiftUI

struct WarningNoticeSheet: View {
    let notification: AppNotification
    @Environment(\.dismiss) private var dismiss

    /// 백엔드 자동 차단 기준 (AdminReportService.BLOCK_THRESHOLD)
    static let blockThreshold = 3

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Image(NotificationKind.warning.iconName)
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(width: 34, height: 34)
                        .frame(width: 44, height: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(NotificationKind.warning.iconBackground))
                        .accessibilityHidden(true)
                    Text(notification.title)
                        .font(.egDisplay(24, relativeTo: .title2))
                        .foregroundStyle(Color.EG.textBody)
                        .accessibilityAddTraits(.isHeader)
                }

                VStack(alignment: .leading, spacing: 12) {
                    row("사유", notification.body)
                    row("받은 날", notification.createdAt.formatted(
                        .dateTime.locale(Locale(identifier: "ko_KR")).year().month().day()))

                    Text("유효한 신고가 \(Self.blockThreshold)번 쌓이면 이용이 차단돼요. 차단되면 해제될 때까지 로그인할 수 없어요. 커뮤니티 이용 규칙을 지켜 주세요.")
                        .font(.egCaptionSmall)
                        .lineSpacing(4)
                        .foregroundStyle(Color.EG.errorText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.errorTint))
                }
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.EG.outline, lineWidth: 2))

                Button("확인") { dismiss() }
                    .buttonStyle(.eg(.secondary, size: .medium, fullWidth: true))
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.EG.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .foregroundStyle(Color.EG.textSecondary)
            Spacer(minLength: 0)
            Text(value)
                .fontWeight(.bold)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Color.EG.textBody)
        }
        .font(.egBodyRegular)
        .accessibilityElement(children: .combine)
    }
}
