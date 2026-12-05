//
//  EGSheet.swift
//  evergarden
//
//  아래에서 올라오는 시트 (디자인 '모달 · 시트 · 토스트 틀' ①②)
//  - 바탕 #FBF4E8, 위 테두리 3px 진한 갈색, 위 모서리 26, 손잡이 44×5
//  - 액션 시트: 제목 없이 항목만, 위험한 항목은 빨간 바탕으로 맨 아래, 그 아래 '닫기'
//  - 입력 시트: 제목(Jua 21) + ✕ 닫기 → 입력 → 결과 미리보기 → 맨 아래 주 버튼 하나
//  - 시트 위에 시트를 올리지 않습니다. 시트에서 위험 동작 → 시트를 닫고 확인창.
//  - 닫기: 바깥 탭 · 아래로 끌기 · ✕ (iOS 기본 시트 동작)
//
//  사용 예 (입력 시트):
//    .egSheet(isPresented: $showImport, title: "언제 떠나세요?") {
//        EGTextField("여행 시작일", text: $date)
//        Button("가져오기") { ... }.buttonStyle(.eg(.confirm, fullWidth: true))
//    }
//
//  사용 예 (액션 시트):
//    .egSheet(isPresented: $showMenu) {
//        EGSheetRow("게시물 수정", systemImage: "pencil") { ... }
//        EGSheetRow("게시물 삭제", systemImage: "trash", role: .destructive) { ... }
//        EGSheetCloseButton()
//    }
//
import SwiftUI

extension View {
    /// 에버가든 시트를 띄웁니다. 내용 높이에 맞춰 올라옵니다.
    /// - Parameter title: 있으면 입력 시트 머리(제목 + ✕), 없으면 액션 시트
    func egSheet<Content: View>(isPresented: Binding<Bool>,
                                title: String? = nil,
                                @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented) {
            EGSheetContainer(title: title, content: content)
        }
    }

    /// 대상이 있을 때 띄우는 시트 (신고처럼 무엇에 대한 시트인지에 따라 제목이 바뀔 때)
    func egSheet<Item: Identifiable, Content: View>(item: Binding<Item?>,
                                                    title: @escaping (Item) -> String?,
                                                    @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item) { value in
            EGSheetContainer(title: title(value)) { content(value) }
        }
    }
}

private struct EGSheetContainer<Content: View>: View {
    let title: String?
    @ViewBuilder let content: () -> Content

    @Environment(\.dismiss) private var dismiss
    @State private var contentHeight: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Capsule()
                .fill(Color.EG.lineMuted)
                .frame(width: 44, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 4)
                .accessibilityHidden(true)

            if let title {
                HStack {
                    Text(title)
                        .font(.egSheetTitle)
                        .foregroundStyle(Color.EG.textTitle)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(Color.EG.textBody)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, -12)
                    .accessibilityLabel("닫기")
                }
            }

            content()
        }
        .padding(.top, 10)
        .padding(.horizontal, 18)
        .padding(.bottom, 24)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(26)
        .presentationBackground {
            ZStack(alignment: .top) {
                Color.EG.background
                EGSheetTopEdge(radius: 26)
                    .stroke(Color.EG.outline, lineWidth: 3)
                    .frame(height: 40)
                    .offset(y: 1.5)
            }
        }
    }
}

/// 시트 위쪽 테두리만 그리는 모양 (양쪽 모서리 곡선 + 윗변)
private struct EGSheetTopEdge: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        p.addArc(center: CGPoint(x: rect.minX + radius, y: rect.minY + radius),
                 radius: radius, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius),
                 radius: radius, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
        return p
    }
}

// MARK: - 액션 시트 항목

struct EGSheetRow: View {
    enum Role { case normal, destructive }

    let title: String
    var systemImage: String? = nil
    var role: Role = .normal
    let action: () -> Void

    @Environment(\.dismiss) private var dismiss

    init(_ title: String, systemImage: String? = nil, role: Role = .normal, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.role = role
        self.action = action
    }

    var body: some View {
        Button {
            dismiss()
            action()
        } label: {
            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 20)
                }
                Text(title)
                    .font(.egBody(15, .bold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(role == .destructive ? Color.EG.errorEmphasis : Color.EG.textTitle)
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(role == .destructive ? Color.EG.errorTint : Color.EG.surfaceSunken)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.egCard)
    }
}

/// 액션 시트 맨 아래 '닫기'
struct EGSheetCloseButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button("닫기") { dismiss() }
            .font(.egBody(14, .bold))
            .foregroundStyle(Color.EG.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .buttonStyle(.plain)
    }
}

#Preview("시트") {
    @Previewable @State var showMenu = false
    @Previewable @State var showInput = false
    @Previewable @State var date = "2026.12.19 (토)"
    let _ = EGFont.registerAll()

    VStack(spacing: 16) {
        Button("액션 시트") { showMenu = true }.buttonStyle(.eg(.secondary))
        Button("입력 시트") { showInput = true }.buttonStyle(.eg(.secondary))
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .egPixelBackground(.community)
    .egSheet(isPresented: $showMenu) {
        EGSheetRow("게시물 수정", systemImage: "pencil") {}
        EGSheetRow("게시물 삭제", systemImage: "trash", role: .destructive) {}
        EGSheetCloseButton()
    }
    .egSheet(isPresented: $showInput, title: "언제 떠나세요?") {
        Text("시작일만 정하면 일정이 맞춰져요.")
            .font(.egCaption)
            .foregroundStyle(Color.EG.textSecondary)
            .padding(.top, -6)
        EGTextField("여행 시작일", text: $date)
        EGBanner(.success, "12.19 – 12.20 · 6곳이 복사돼요")
        Button("가져오기") { showInput = false }
            .buttonStyle(.eg(.confirm, fullWidth: true))
            .padding(.top, 6)
    }
}
