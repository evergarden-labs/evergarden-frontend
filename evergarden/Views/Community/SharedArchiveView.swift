//
//  SharedArchiveView.swift
//  evergarden
//
//  공유된 아카이브 미리보기 (COMM-03) — 디자인 캔버스 'SharedArchive'
//  위: 테마 머리띠(뒤로 · '미리보기 · 테마' 배지 · 제목 · '○○의 아카이브 · 사진 n')
//  가운데: 아카이브 보기와 같은 쪽(사진 · 캡션 · 스티커), 넘겨 보기 · 누르면 크게
//  아래: '사진 · 영상은 빼고 테마와 배치(틀)만 가져와요' + 이 틀로 내 아카이브 만들기
//  읽기 전용이에요. 꾸미기 · 설정은 없어요
//
import SwiftUI

struct SharedArchiveView: View {
    let archive: SharedArchiveSummary
    let authorName: String
    /// 내 글이면 틀 가져오기 버튼을 숨겨요
    let canImport: Bool
    var onGone: () -> Void = {}

    @State private var model: SharedArchiveModel
    @State private var viewing: ArchiveItem?
    @State private var showImport = false
    @State private var importedArchive: ArchiveDetail?
    @Environment(\.dismiss) private var dismiss

    private let cream = Color(hex: "#FFF1DC")

    init(postId: Int64, archive: SharedArchiveSummary, authorName: String, canImport: Bool,
         onGone: @escaping () -> Void = {}) {
        self.archive = archive
        self.authorName = authorName
        self.canImport = canImport
        self.onGone = onGone
        _model = State(initialValue: SharedArchiveModel(postId: postId))
    }

    /// 받아 오기 전엔 게시물에 담긴 요약으로 머리띠를 그려요
    private var theme: ArchiveTheme { model.archive?.theme ?? archive.theme }
    private var designKey: String { model.archive?.designKey ?? "" }

    var body: some View {
        let style = ArchiveDetailStyle(theme: theme, designKey: designKey)
        VStack(spacing: 0) {
            header(style)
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
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { if model.archive == nil { await model.load() } }
        .onChange(of: model.phase) { _, phase in
            if phase == .gone { onGone() }
        }
        .fullScreenCover(item: $viewing) { item in
            ArchiveMediaViewer(items: model.items, startId: item.itemId)
        }
        .egSheet(isPresented: $showImport, title: "이 틀로 만들어요") {
            ArchiveImportSheet(postId: model.postId, archive: archive,
                               onDone: { created in
                                   Task {
                                       try? await Task.sleep(for: .milliseconds(450))
                                       importedArchive = created
                                   }
                               },
                               onSourceGone: { Task { await model.load() } })
        }
        .navigationDestination(item: $importedArchive) { created in
            ArchiveDetailView(archive: created.summary)
        }
    }

    // MARK: - 머리띠

    private func header(_ style: ArchiveDetailStyle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 19, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("게시물로 돌아가기")
                Spacer()
                Label("미리보기 · \(style.badge)", systemImage: "eye")
                    .font(.egBody(12, .bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .overlay(Capsule().stroke(cream.opacity(0.7), lineWidth: 1.5))
                    .shadow(color: Color(hex: "#2E1D12").opacity(0.45), radius: 0, y: 1)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }

            Text(model.archive?.title ?? archive.title)
                .font(.egDisplay(30))
                .shadow(color: Color(hex: "#2E1D12"), radius: 0, y: 3)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            let rest = Text("의 아카이브" + (model.subtitle.isEmpty ? "" : " · \(model.subtitle)"))
                .font(.egBody(13, .bold)).foregroundColor(Color(hex: "#FFF6E8"))
            Text("\(Text(authorName).font(.egBody(13, .bold)).foregroundColor(cream))\(rest)")
                .shadow(color: Color(hex: "#2E1D12").opacity(0.55), radius: 0, y: 1)
        }
        .foregroundStyle(cream)
        .padding(EdgeInsets(top: 4, leading: 16, bottom: 18, trailing: 16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                style.headerColor
                Color.black.opacity(0.12).frame(height: 10).frame(maxHeight: .infinity, alignment: .bottom)
            }
            .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(hex: "#2E1D12")).frame(height: 4)
        }
    }

    // MARK: - 본문

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed(let error):
            EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
        case .gone:
            EGEmptyStateView(title: "삭제된 아카이브예요",
                             message: "작성자가 원본 아카이브나 게시물을 지워서 볼 수 없어요.") {
                Button("게시물로 돌아가기") { dismiss() }
                    .buttonStyle(.eg(.secondary, size: .medium))
            }
        case .loaded:
            VStack(spacing: 14) {
                pager
                pageControls
                bottomBar
            }
            .padding(.top, 18)
        }
    }

    private var pager: some View {
        TabView(selection: $model.currentPage) {
            ForEach(model.pages) { page in
                ArchivePageView(page: page, pageCount: model.pages.count, theme: theme,
                                designKey: designKey, startDate: model.archive?.startDate,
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
            Text("\(model.currentPage + 1) / \(model.pages.count) 쪽 · 넘겨보기")
                .font(.egBody(13, .bold))
                .foregroundStyle(cream)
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

    @ViewBuilder
    private var bottomBar: some View {
        if canImport {
            VStack(spacing: 8) {
                Text("사진 · 영상은 빼고 테마와 배치(틀)만 가져와요")
                    .font(.egBody(12, .bold))
                    .foregroundStyle(cream)
                    .shadow(color: Color(hex: "#2E1D12").opacity(0.6), radius: 0, y: 1)
                Button("이 틀로 내 아카이브 만들기") { showImport = true }
                    .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        } else {
            Color.clear.frame(height: 12)
        }
    }
}
