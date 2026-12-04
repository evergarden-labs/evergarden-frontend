//
//  EGToast.swift
//  evergarden
//
//  토스트 (디자인 '모달 · 시트 · 토스트 틀' ⑤)
//  - 짧은 결과 알림. 화면 아래(탭 바 위)에 3초 동안 보였다가 사라집니다
//  - 되돌릴 수 있으면 오른쪽에 [되돌리기]. 확인창 대신 토스트 + 되돌리기를 먼저 고려합니다
//  - 409 ALREADY_* 같은 중복 요청도 짧게 토스트로 알립니다 (COMMON-05)
//
//  사용 예:
//    @State private var toast: EGToast?
//    ...
//    .egToast($toast)
//    ...
//    toast = EGToast("일정에 추가했어요")
//    toast = EGToast("좋아요를 취소했어요", actionTitle: "되돌리기") { undoUnlike() }
//
//  탭 바 위에 떠야 하므로 보통 탭 화면 전체를 감싸는 ContentView에 한 번 붙여서 씁니다.
//
import SwiftUI

struct EGToast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    /// 보이는 시간(초)
    var duration: Double = 3

    init(_ message: String, actionTitle: String? = nil, duration: Double = 3, action: (() -> Void)? = nil) {
        self.message = message
        self.actionTitle = actionTitle
        self.duration = duration
        self.action = action
    }

    static func == (lhs: EGToast, rhs: EGToast) -> Bool { lhs.id == rhs.id }
}

extension View {
    /// - Parameter bottomInset: 화면 아래에서 띄울 거리. 기본값은 하단 탭 바(약 96) 위로 12만큼
    func egToast(_ toast: Binding<EGToast?>, bottomInset: CGFloat = 108) -> some View {
        modifier(EGToastModifier(toast: toast, bottomInset: bottomInset))
    }
}

private struct EGToastModifier: ViewModifier {
    @Binding var toast: EGToast?
    let bottomInset: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let current = toast {
                    EGToastView(toast: current) {
                        current.action?()
                        dismiss(current)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, bottomInset)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: current.id) {
                        AccessibilityNotification.Announcement(current.message).post()
                        try? await Task.sleep(for: .seconds(current.duration))
                        dismiss(current)
                    }
                }
            }
            .animation(.spring(duration: 0.3), value: toast)
            .ignoresSafeArea(.keyboard)
    }

    private func dismiss(_ target: EGToast) {
        // 그사이 새 토스트가 왔으면 그건 지우지 않음
        if toast?.id == target.id { toast = nil }
    }
}

private struct EGToastView: View {
    let toast: EGToast
    let onAction: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(toast.message)
                .font(.egBodyRegular)
                .foregroundStyle(Color.EG.textOnDark)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionTitle = toast.actionTitle {
                Button(action: onAction) {
                    Text(actionTitle)
                        .font(.egDisplay(14, relativeTo: .subheadline))
                        .foregroundStyle(Color.EG.textTitle)
                        .padding(.horizontal, 13)
                        .frame(minHeight: 34)
                        .background(Capsule().fill(Color.EG.buttonPrimary))
                        // 눈에 보이는 버튼은 34지만 누르는 영역은 44
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -5)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, toast.actionTitle == nil ? 16 : 12)
        .padding(.vertical, 12)
        // 그림자는 배경 모양에만 (전체에 주면 글자·버튼마다 그림자가 번짐)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.EG.toast)
                .shadow(color: Color.EG.softShadow, radius: 10, y: 6)
        )
    }
}

#Preview("토스트") {
    @Previewable @State var toast: EGToast?
    @Previewable @State var liked = false
    let _ = EGFont.registerAll()

    VStack(spacing: 16) {
        Button("일정에 추가") { toast = EGToast("일정에 추가했어요") }
            .buttonStyle(.eg(.confirm))
        Button(liked ? "좋아요 취소" : "좋아요") {
            if liked {
                liked = false
                toast = EGToast("좋아요를 취소했어요", actionTitle: "되돌리기") { liked = true }
            } else {
                liked = true
            }
        }
        .buttonStyle(.eg(.secondary))
        Text(liked ? "♥ 좋아요 상태" : "♡ 좋아요 안 함").font(.egCaption).foregroundStyle(Color.EG.textSecondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .egPixelBackground(.community)
    .egToast($toast, bottomInset: 24)
}
