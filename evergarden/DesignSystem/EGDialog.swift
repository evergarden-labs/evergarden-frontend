//
//  EGDialog.swift
//  evergarden
//
//  가운데 확인창 (디자인 '모달 · 시트 · 토스트 틀' ③)
//  - 되돌릴 수 없는 일에만 씁니다: 게시물·댓글·일정·아카이브 삭제, 공동 편집 종료, 회원 탈퇴
//    (되돌릴 수 있으면 확인창 대신 토스트 + 되돌리기를 먼저 고려)
//  - 질문형 제목 + 결과 설명, 버튼은 [취소 | 실행] 순서로 실행이 오른쪽. 위험 실행은 빨강
//  - 바깥을 눌러도 닫히지 않습니다. 취소 버튼으로만 닫힘
//  - 탭 바까지 덮도록 화면 전체(fullScreenCover)에 띄웁니다
//
//  사용 예:
//    .egConfirm(isPresented: $askDelete,
//               title: "게시물을 삭제할까요?",
//               message: "커뮤니티에서 사라지고\n되돌릴 수 없어요.",
//               confirmTitle: "삭제") {
//        deletePost()
//    }
//
import SwiftUI

extension View {
    func egConfirm(isPresented: Binding<Bool>,
                   title: String,
                   message: String? = nil,
                   confirmTitle: String,
                   confirmRole: EGButtonStyle.Role = .danger,
                   cancelTitle: String = "취소",
                   onConfirm: @escaping () -> Void) -> some View {
        modifier(EGConfirmModifier(isPresented: isPresented,
                                   title: title,
                                   message: message,
                                   confirmTitle: confirmTitle,
                                   confirmRole: confirmRole,
                                   cancelTitle: cancelTitle,
                                   onConfirm: onConfirm))
    }
}

private struct EGConfirmModifier: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String?
    let confirmTitle: String
    let confirmRole: EGButtonStyle.Role
    let cancelTitle: String
    let onConfirm: () -> Void

    /// 실제 fullScreenCover 표시 여부. 기본 '아래에서 올라오는' 애니메이션을 끄고
    /// 안쪽에서 직접 페이드 + 살짝 커지는 애니메이션을 줍니다.
    @State private var coverShown = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented, initial: true) { _, newValue in
                guard newValue != coverShown else { return }
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { coverShown = newValue }
            }
            .fullScreenCover(isPresented: $coverShown) {
                EGConfirmDialog(title: title,
                                message: message,
                                confirmTitle: confirmTitle,
                                confirmRole: confirmRole,
                                cancelTitle: cancelTitle,
                                onFinish: { confirmed in
                                    isPresented = false
                                    if confirmed { onConfirm() }
                                })
                .presentationBackground(.clear)
            }
    }
}

private struct EGConfirmDialog: View {
    let title: String
    let message: String?
    let confirmTitle: String
    let confirmRole: EGButtonStyle.Role
    let cancelTitle: String
    let onFinish: (Bool) -> Void

    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.EG.dimStrong
                .ignoresSafeArea()
                .opacity(appeared ? 1 : 0)
                .accessibilityHidden(true)

            VStack(spacing: 10) {
                Text(title)
                    .font(.egSheetTitle)
                    .foregroundStyle(Color.EG.textTitle)
                    .accessibilityAddTraits(.isHeader)

                if let message {
                    Text(message)
                        .font(.egBodyRegular)
                        .lineSpacing(5)
                        .foregroundStyle(Color.EG.textSecondary)
                }

                HStack(spacing: 8) {
                    Button(cancelTitle) { close(confirmed: false) }
                        .buttonStyle(.eg(.secondary, fullWidth: true))
                    Button(confirmTitle) { close(confirmed: true) }
                        .buttonStyle(.eg(confirmRole, fullWidth: true))
                }
                .padding(.top, 6)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.top, 22)
            .padding(.bottom, 18)
            // 그림자는 배경 모양에만 (전체에 주면 글자·버튼마다 그림자가 번짐)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.EG.surface)
                    .shadow(color: Color.EG.softShadow, radius: 10, y: 8)
            )
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 3))
            .padding(.horizontal, 28)
            .scaleEffect(appeared ? 1 : 0.94)
            .opacity(appeared ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear {
            withAnimation(.spring(duration: 0.22)) { appeared = true }
        }
    }

    private func close(confirmed: Bool) {
        withAnimation(.easeOut(duration: 0.15)) { appeared = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { onFinish(confirmed) }
        }
    }
}

#Preview("확인창") {
    @Previewable @State var ask = false
    @Previewable @State var result = "아직 고르지 않음"
    let _ = EGFont.registerAll()

    VStack(spacing: 16) {
        Button("게시물 삭제") { ask = true }.buttonStyle(.eg(.danger))
        Text(result).font(.egCaption).foregroundStyle(Color.EG.textSecondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .egPixelBackground(.community)
    .egConfirm(isPresented: $ask,
               title: "게시물을 삭제할까요?",
               message: "커뮤니티에서 사라지고\n되돌릴 수 없어요.",
               confirmTitle: "삭제") {
        result = "삭제를 눌렀어요"
    }
}
