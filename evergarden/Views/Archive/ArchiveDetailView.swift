//
//  ArchiveDetailView.swift
//  evergarden
//
//  아카이브 보기 (ARCH-05) — 테마별 쪽을 옆으로 넘겨 봐요
//  머리띠(제목 · 기간 · 사진 수 · 일정 연결 · 함께하는 사람) → 쪽 → 쪽 넘김 → 꾸미기
//  - 사진 · 영상을 누르면 크게 보기
//  - 꾸미기(사진 넣기 · 옮기기 · 캡션 · 대표)는 ArchiveEditView — 같은 모델을 함께 써요
//  - 공동 편집이 끝난 아카이브는 보기만 (꾸미기 없음)
//  - 머리띠 톱니 → 설정(ArchiveSettingsView). 지우면 목록으로 돌아가요
//  - 공유(커뮤니티 단계)는 아직 없어요
//
import SwiftUI

struct ArchiveDetailView: View {
    @State private var model: ArchiveDetailModel
    @State private var editing = false
    @State private var viewing: ArchiveItem?
    @State private var showTrip = false
    @State private var showSettings = false
    @State private var toast: EGToast?
    @Environment(\.dismiss) private var dismiss

    init(archive: ArchiveSummary) {
        _model = State(initialValue: ArchiveDetailModel(archive: archive))
    }

    init(model: ArchiveDetailModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        let style = ArchiveDetailStyle(theme: model.theme, designKey: model.designKey)
        VStack(spacing: 0) {
            ArchiveDetailHeader(model: model, style: style, onBack: { dismiss() }, onTrip: { showTrip = true },
                                onSettings: { showSettings = true })
            content
        }
        .background {
            ZStack {
                style.background
                if let backdrop = style.backdrop {
                    Color.clear.archiveTiled(backdrop.imageName).opacity(0.55).blendMode(.multiply)
                }
            }
            .ignoresSafeArea()
        }
        .egToast($toast)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await model.load() }
        // 함께 편집 중이면 실시간 알림을 받아요 (화면을 떠나면 끊고, 돌아오면 다시 받아요)
        .task(id: model.detail?.collaborationStatus) { await model.runRealtime() }
        .onChange(of: model.transientMessage) { _, message in
            guard let message, !editing else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .fullScreenCover(item: $viewing) { item in
            ArchiveMediaViewer(items: model.items, startId: item.itemId)
        }
        .onChange(of: model.isReadOnly) { _, closed in
            if closed { toast = EGToast("공동 편집이 끝났어요. 이제 보기만 할 수 있어요.") }
        }
        .fullScreenCover(isPresented: $editing) {
            ArchiveEditView(archive: model, onLeftArchive: {
                // 공동 편집에서 나감 → 꾸미기를 닫고, 닫히는 애니메이션 뒤 보기도 닫아 목록으로
                editing = false
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    dismiss()
                }
            })
        }
        .navigationDestination(isPresented: $showTrip) {
            if let tripId = model.detail?.linkedTripId {
                TripDetailView(model: TripDetailModel(tripId: tripId))
            }
        }
        .navigationDestination(isPresented: $showSettings) {
            // 지우면 설정을 닫고, 돌아오는 애니메이션이 끝나면 보기도 닫아 목록으로 (목록은 돌아올 때 새로 받아요)
            // 설정이 위에 있을 땐 보기 화면의 dismiss가 먹지 않아서 차례로 닫아요
            ArchiveSettingsView(archive: model, onDeleted: {
                showSettings = false
                Task {
                    try? await Task.sleep(for: .milliseconds(450))
                    dismiss()
                }
            })
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed(let error):
            EGErrorStateView(error: error, retry: { Task { await model.retry() } }, back: { dismiss() })
        case .loaded:
            VStack(spacing: 14) {
                if model.isReadOnly {
                    EGBanner(.warning, title: "보기만 할 수 있어요", "공동 편집이 끝난 아카이브예요.")
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                }
                pager
                pageControls
                bottomBar
            }
            .padding(.top, model.isReadOnly ? 0 : 18)
        }
    }

    // MARK: - 쪽

    private var pager: some View {
        TabView(selection: $model.currentPage) {
            ForEach(model.pages) { page in
                ArchivePageView(page: page, pageCount: model.pages.count, theme: model.theme,
                                designKey: model.designKey, startDate: model.detail?.startDate,
                                onOpen: { viewing = $0 })
                    .padding(.horizontal, 14)
                    .padding(.top, 10)
                    .padding(.bottom, 8)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .tag(page.index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxHeight: .infinity)
    }

    private var pageControls: some View {
        HStack(spacing: 14) {
            pageButton("‹", label: "이전 쪽", enabled: model.currentPage > 0) { model.currentPage -= 1 }
            Text("\(model.currentPage + 1) / \(model.pages.count) 쪽")
                .font(.egBody(13, .bold))
                .foregroundStyle(Color(hex: "#FFF1DC"))
                .shadow(color: Color(hex: "#2E1D12").opacity(0.6), radius: 0, y: 1)
                .monospacedDigit()
            pageButton("›", label: "다음 쪽", enabled: model.currentPage < model.pages.count - 1) { model.currentPage += 1 }
        }
        .opacity(model.pages.count > 1 ? 1 : 0)
        .accessibilityHidden(model.pages.count <= 1)
    }

    private func pageButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.25)) { action() }
        } label: {
            Text(symbol)
                .font(.egDisplay(18))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.EG.surface))
                .overlay(Circle().stroke(Color.EG.outline, lineWidth: 2))
                .background(Circle().fill(Color.EG.outline).offset(y: 3))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(label)
    }

    // MARK: - 아래 버튼

    @ViewBuilder
    private var bottomBar: some View {
        if model.canAddMedia {
            Button("꾸미기") { editing = true }
                .buttonStyle(.eg(.primary, fullWidth: true))
                .accessibilityHint("사진 넣기 · 옮기기 · 캡션 · 대표 사진")
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        } else {
            Color.clear.frame(height: 12)
        }
    }
}

// MARK: - 머리띠

private struct ArchiveDetailHeader: View {
    let model: ArchiveDetailModel
    let style: ArchiveDetailStyle
    var onBack: () -> Void
    var onTrip: () -> Void
    var onSettings: () -> Void

    private let cream = Color(hex: "#FFF1DC")

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 19, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
                Spacer()
                Text(style.badge)
                    .font(.egBody(12, .bold))
                    .tracking(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .overlay(Capsule().stroke(cream.opacity(0.7), lineWidth: 1.5))
                    .shadow(color: Color(hex: "#2E1D12").opacity(0.45), radius: 0, y: 1)
                Spacer()
                if model.canOpenSettings {
                    Button(action: onSettings) {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 19, weight: .bold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("아카이브 설정")
                } else {
                    // 가운데 맞춤용
                    Color.clear.frame(width: 44, height: 44)
                }
            }

            Text(model.title)
                .font(.egDisplay(30))
                .shadow(color: Color(hex: "#2E1D12"), radius: 0, y: 3)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Text(model.subtitle)
                .font(.egBody(13, .bold))
                .foregroundStyle(Color(hex: "#FFF6E8"))
                // 귤 · 벚꽃 · 눈 같은 밝은 머리띠에서도 읽히게
                .shadow(color: Color(hex: "#2E1D12").opacity(0.55), radius: 0, y: 1)

            chips
        }
        .foregroundStyle(cream)
        .padding(EdgeInsets(top: 4, leading: 16, bottom: 18, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                style.headerColor
                if style.headerStripes { DiagonalStripes().opacity(0.05) }
                Color.black.opacity(0.12).frame(height: 10).frame(maxHeight: .infinity, alignment: .bottom)
            }
            .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: "#2E1D12")).frame(height: 4)
        }
    }

    @ViewBuilder
    private var chips: some View {
        let linked = model.detail?.linkedTripId != nil
        let members = model.members
        let status = model.detail?.collaborationStatus ?? .none
        if linked || (status != .none && !members.isEmpty) {
            HStack(spacing: 8) {
                if linked {
                    Button(action: onTrip) {
                        HStack(spacing: 6) {
                            Image(systemName: "link").font(.system(size: 12, weight: .bold))
                            Text("일정 연결됨").font(.egBody(12, .bold))
                        }
                        .foregroundStyle(Color(hex: "#3B2A1E"))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(cream))
                        .overlay(Capsule().stroke(Color.EG.outline, lineWidth: 2))
                        .background(Capsule().fill(Color.EG.outline).offset(y: 3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("연결된 여행 일정을 열어요")
                }
                if status != .none, !members.isEmpty {
                    HStack(spacing: 6) {
                        HStack(spacing: -6) {
                            ForEach(Array(members.prefix(3).enumerated()), id: \.element.id) { index, member in
                                Text(String(member.nickname.prefix(1)))
                                    .font(.egBody(10, .bold))
                                    .foregroundStyle(Color(hex: "#3B2A1E"))
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(avatarColors[index % avatarColors.count]))
                                    .overlay(Circle().stroke(cream, lineWidth: 2))
                            }
                        }
                        Text(status == .closed ? "공동 편집 종료 · 보기만"
                             : members.count > 1 ? "\(members.count)명이 함께 만드는 중"
                             : "공동 편집 중 · 아직 혼자예요") // 초대만 했거나 다른 사람이 모두 나갔을 때
                            .font(.egBody(12, .bold))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var avatarColors: [Color] { [Color(hex: "#F4A9A3"), Color(hex: "#8CC47E"), Color(hex: "#F9D58C")] }
}

/// 가죽 머리띠 빗금 (책)
private struct DiagonalStripes: View {
    var body: some View {
        Canvas { context, size in
            var x: CGFloat = -size.height
            while x < size.width {
                var path = Path()
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                context.stroke(path, with: .color(.black), lineWidth: 3)
                x += 6
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - 미리보기

#Preview("아카이브 보기 · 폴라로이드") {
    let _ = EGFont.registerAll()
    NavigationStack {
        ArchiveDetailView(archive: ArchiveSummary(archiveId: 5, title: "테스트", theme: .polaroid, designKey: "polaroid_mint",
                                                  coverImageUrl: nil, startDate: nil, endDate: nil, itemCount: 0,
                                                  collaborationStatus: .none, myRole: .owner, linkedTripId: nil,
                                                  createdAt: .now))
    }
}
