//
//  ArchiveEditView.swift
//  evergarden
//
//  아카이브 꾸미기 (ARCH-06 · ARCH-07 · ARCH-08 · ArchiveEdit · EditAlbum · EditPolaroid · EditScrapbook 디자인)
//  - 머리띠: 완료 · 제목 · 저장 상태
//  - 쪽: 폴라로이드 · 스크랩북은 끌어서 옮기기 · 모서리로 크기 · 위 손잡이로 회전
//        책 · 앨범은 칸을 눌러 고르고 앞 · 뒤로 순서만 바꿔요
//  - 고른 사진 도구: 캡션(300자) · ☆ 대표 · 쪽/순서 옮기기 · 맨 앞 · 빼기
//  - 아래: 사진 · 영상 넣기 · 자동 배치(미리 보고 적용)
//  - 스티커: 서랍에서 골라 붙이고, 끌어서 옮기기 · 크기 · 회전 · 맨 앞 · 떼기 (모든 테마에서 사진 위)
//  - 함께 편집: 머리띠에 지금 접속한 사람 · 함께 꾸미는 사람(초대) 버튼. 남이 내가 고른 사진을 바꾸면 알려요
//    공동 편집이 끝나면(내가 끝내든 알림으로 받든) 꾸미기를 닫고 보기 화면으로 돌아가요
//
import PhotosUI
import SwiftUI

struct ArchiveEditView: View {
    @State private var editor: ArchiveEditModel
    @State private var caption = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var showUploadCard = false
    @State private var confirmRemove: ArchiveItem?
    @State private var toast: EGToast?
    @State private var showMembers = false
    /// 남이 내가 고른 사진 · 스티커를 바꿨다는 알림 (잠깐 보여요)
    @State private var conflict: ArchiveDetailModel.RemoteNotice?
    @FocusState private var captionFocused: Bool
    /// 사진 도구 줄의 '캡션'을 눌러 키보드 위 입력칸을 연 상태
    @State private var editingCaption = false
    @State private var toolbarSize = CGSize(width: 240, height: 40)
    @Environment(\.dismiss) private var dismiss

    private let background = Color(hex: "#EDE6DA")
    private let panel = Color(hex: "#FBF4E8")
    private let ink = Color(hex: "#5A3E2B")

    /// 공동 편집에서 나갔을 때 — 보기 화면까지 닫아요
    var onLeftArchive: () -> Void = {}

    init(archive: ArchiveDetailModel, onLeftArchive: @escaping () -> Void = {}) {
        _editor = State(initialValue: ArchiveEditModel(archive: archive))
        self.onLeftArchive = onLeftArchive
    }

    private var archive: ArchiveDetailModel { editor.archive }

    var body: some View {
        // 사진 · 스티커를 골라도 아래 칸이 새로 생기지 않아요 — 쪽 크기가 흔들리지 않게
        // 사진 도구는 쪽 위 사진 옆에, 캡션 입력은 키보드 바로 위에 떠요
        VStack(spacing: 0) {
            header
            if editor.isPreviewing {
                EGBanner(.info, title: "찍은 순서대로 놓아 봤어요", "적용하기 전에는 저장되지 않아요.")
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
            }
            canvas
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .frame(maxHeight: .infinity, alignment: .top)
                // 잠깐 떴다 사라지는 알림은 쪽 위에 겹쳐요 — 쪽 크기가 흔들리지 않게
                .overlay(alignment: .top) { liveBanner }
            pageControls
                .padding(.vertical, 8)
            if editor.showsStickerDrawer {
                stickerDrawer
            }
            bottomBar
        }
        .background(background.ignoresSafeArea())
        // 키보드가 올라와도 쪽은 그대로 — 캡션 입력칸만 키보드 위로 (아래 overlay)
        .ignoresSafeArea(.keyboard)
        .overlay(alignment: .bottom) {
            if showUploadCard {
                ArchiveUploadCard(upload: archive.upload,
                                  onRetry: { Task { await archive.retryUpload() } },
                                  onClose: { showUploadCard = false; archive.upload.reset() })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 90)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showUploadCard)
        .animation(.easeOut(duration: 0.2), value: editor.selectedId)
        .animation(.easeOut(duration: 0.2), value: editor.selectedStickerId)
        .animation(.easeOut(duration: 0.2), value: editor.showsStickerDrawer)
        .animation(.easeOut(duration: 0.2), value: editingCaption)
        .egToast($toast)
        .overlay(alignment: .bottom) {
            if editingCaption, let item = editor.selected {
                captionBar(item)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .egConfirm(isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } }),
                   title: confirmRemove?.media.type == .video ? "이 영상을 아카이브에서 뺄까요?" : "이 사진을 아카이브에서 뺄까요?",
                   message: "사진 파일은 남아 있어요.\n캡션과 자리는 사라져요.",
                   confirmTitle: "빼기") {
            guard let item = confirmRemove else { return }
            Task { await editor.remove(item) }
        }
        .onChange(of: editor.selectedId) { old, _ in
            // 캡션을 쓰다가 다른 사진을 고르면 쓰던 사진에 저장해요
            if editingCaption, let old, let item = archive.items.first(where: { $0.itemId == old }) {
                let text = caption
                Task { await editor.saveCaption(item, text) }
            }
            editingCaption = false
            caption = editor.selected?.caption ?? ""
        }
        .onChange(of: captionFocused) { _, focused in
            if !focused {
                saveCaption()
                editingCaption = false
            }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            showUploadCard = true
            Task { await archive.addMedia(items) }
        }
        .onChange(of: archive.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            archive.transientMessage = nil
        }
        .onChange(of: archive.remoteNotice) { _, notice in
            guard let notice else { return }
            let mine = (notice.itemId != nil && notice.itemId == editor.selectedId)
                || (notice.decorationId != nil && notice.decorationId == editor.selectedStickerId)
            guard mine else { return }
            withAnimation { conflict = notice }
            Task {
                try? await Task.sleep(for: .seconds(5))
                if conflict?.id == notice.id { withAnimation { conflict = nil } }
            }
        }
        .onChange(of: archive.isReadOnly) { _, closed in
            // 공동 편집이 끝남 → 보기만 (보기 화면이 안내를 띄워요)
            if closed { dismiss() }
        }
        .fullScreenCover(isPresented: $showMembers) {
            ArchiveMembersView(archive: archive,
                               onLeft: {
                                   showMembers = false
                                   onLeftArchive()
                               },
                               onClosed: { showMembers = false })
        }
    }

    // MARK: - 머리띠

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                saveCaption()
                dismiss()
            } label: {
                Text("완료")
                    .font(.egDisplay(16))
                    .foregroundStyle(Color(hex: "#FFF6E8"))
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Capsule().fill(Color(hex: "#5E8C4A")))
                    .overlay(Capsule().stroke(ink, lineWidth: 2))
                    .background(Capsule().fill(ink).offset(y: 3))
            }
            .buttonStyle(.plain)
            .disabled(editor.isPreviewing)

            VStack(alignment: .leading, spacing: 2) {
                Text(archive.title)
                    .font(.egDisplay(18))
                    .foregroundStyle(Color(hex: "#3B2A1E"))
                    .lineLimit(1)
                Text(saveText)
                    .font(.egBody(12, .bold))
                    .foregroundStyle(editor.saveState == .failed ? Color(hex: "#C2554B") : ink.opacity(0.7))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            liveEditors
            Button {
                saveCaption()
                showMembers = true
            } label: {
                Image(systemName: "person.badge.plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Color(hex: "#4A3426"))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color(hex: "#FFFAF2")))
                    .overlay(Circle().stroke(ink, lineWidth: 2))
                    .background(Circle().fill(ink).offset(y: 3))
            }
            .buttonStyle(.plain)
            .disabled(editor.isPreviewing)
            .accessibilityLabel("함께 꾸미는 사람 · 초대")
        }
        .padding(EdgeInsets(top: 8, leading: 16, bottom: 12, trailing: 16))
        .background(panel.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Rectangle().fill(ink).frame(height: 3) }
    }

    /// 지금 접속한 사람 동그라미 (나 빼고 최대 3명, 나는 머리띠 글로 알 수 있어요)
    @ViewBuilder
    private var liveEditors: some View {
        let others = archive.realtime.activeEditors.filter { $0.userId != archive.myUserId }
        if archive.realtime.state == .live, !others.isEmpty {
            HStack(spacing: -8) {
                ForEach(others.prefix(3)) { editor in
                    Text(String(editor.nickname.prefix(1)))
                        .font(.egBody(12, .bold))
                        .foregroundStyle(Color(hex: "#3B2A1E"))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(ArchiveMemberColors.color(for: editor.userId)))
                        .overlay(Circle().stroke(panel, lineWidth: 2))
                        .overlay(alignment: .bottomTrailing) {
                            Circle().fill(Color(hex: "#3FA34D")).frame(width: 10, height: 10)
                                .overlay(Circle().stroke(panel, lineWidth: 2))
                        }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("지금 접속한 사람 \(others.map(\.nickname).joined(separator: ", "))")
        }
    }

    /// 함께 편집 알림 — 다른 사람이 내가 고르고 있는 걸 바꿨을 때 · 연결이 끊겼을 때
    @ViewBuilder
    private var liveBanner: some View {
        Group {
            if editor.isPreviewing {
                EmptyView()
            } else if let conflict {
                EGBanner(.warning,
                         title: "\(conflict.nickname)님이 방금 이 \(conflict.itemId != nil ? "사진을" : "스티커를") 바꿨어요.",
                         "같은 것을 함께 고치면 나중에 저장된 쪽이 남아요.")
            } else if archive.realtime.state == .reconnecting {
                EGBanner(.info, title: "연결이 잠깐 끊겼어요.", "다시 연결하면서 최신 상태를 불러오는 중이에요.")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var saveText: String {
        // 함께 편집 중이면 접속 상태를 먼저 (저장 실패 · 저장 중은 그대로 보여요)
        if editor.saveState != .failed, editor.saveState != .saving, archive.detail?.collaborationStatus == .open {
            switch archive.realtime.state {
            case .reconnecting: return "다시 연결하는 중…"
            case .live where archive.liveEditorCount > 1: return "\(archive.liveEditorCount)명 함께 편집 중"
            default: break
            }
        }
        switch editor.saveState {
        case .idle: return "꾸미는 중 · 바꾸면 바로 저장돼요"
        case .saving: return "저장 중…"
        case .saved: return "저장했어요"
        case .failed: return "저장하지 못했어요"
        }
    }

    // MARK: - 쪽

    private var canvas: some View {
        let page = editor.page
        return GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                if editor.isFreeLayout, !editor.isPreviewing {
                    FreeLayoutCanvas(editor: editor, page: page, designKey: archive.designKey, size: size,
                                     onRemove: { confirmRemove = $0 })
                } else {
                    // 스티커는 위 층에서 따로 그리고 만져요
                    ArchivePageView(page: page.withoutDecorations, pageCount: editor.pages.count, theme: editor.theme,
                                    designKey: archive.designKey, startDate: archive.detail?.startDate,
                                    selectedId: editor.selectedId,
                                    onOpen: { item in editor.select(editor.selectedId == item.itemId ? nil : item) })
                        .contentShape(Rectangle())
                        .onTapGesture { editor.clearSelection() }
                        .allowsHitTesting(!editor.isPreviewing)
                }
                StickerEditLayer(editor: editor, decorations: page.decorations, size: size)
                    .allowsHitTesting(!editor.isPreviewing)
                    .zIndex(2)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .coordinateSpace(.named(FreeItem.space))
            .overlayPreferenceValue(SelectedItemBoundsKey.self) { anchor in
                GeometryReader { proxy in
                    if let anchor, let item = editor.selected, !editor.isPreviewing {
                        itemToolbar(item)
                            .onGeometryChange(for: CGSize.self) { $0.size } action: { toolbarSize = $0 }
                            .position(toolbarPosition(around: proxy[anchor], in: proxy.size))
                    }
                }
            }
        }
        .aspectRatio(ArchivePaging.pageAspect, contentMode: .fit)
    }

    private var pageControls: some View {
        let count = editor.pages.count
        return HStack(spacing: 14) {
            pageButton("‹", label: "이전 쪽", enabled: archive.currentPage > 0) { archive.currentPage -= 1 }
            Text("\(min(archive.currentPage, count - 1) + 1) / \(count) 쪽")
                .font(.egBody(13, .bold))
                .foregroundStyle(ink)
                .monospacedDigit()
            pageButton("›", label: "다음 쪽", enabled: archive.currentPage < count - 1) { archive.currentPage += 1 }
        }
    }

    private func pageButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            editor.clearSelection()
            withAnimation(.easeOut(duration: 0.2)) { action() }
        } label: {
            Text(symbol)
                .font(.egDisplay(18))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .frame(width: 34, height: 34)
                .background(Circle().fill(panel))
                .overlay(Circle().stroke(ink, lineWidth: 2))
                .background(Circle().fill(ink).offset(y: 3))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }

    // MARK: - 고른 사진 도구 (쪽 위에 떠요)

    /// 고른 사진 바로 아래에 붙는 작은 도구 줄. 자리가 없으면 위, 그래도 없으면 사진 안쪽 아래
    private func itemToolbar(_ item: ArchiveItem) -> some View {
        HStack(spacing: 2) {
            barButton("text.bubble", "캡션") {
                editingCaption = true
            }
            if editor.isFreeLayout {
                let page = editor.pageIndex(of: item)
                barButton("chevron.left", "앞 쪽", enabled: page > 0) { await editor.moveToPage(item, by: -1) }
                    .accessibilityLabel("앞 쪽으로 옮기기")
                barButton("chevron.right", "다음 쪽", enabled: page < ArchiveLayoutLimit.maxPage) {
                    await editor.moveToPage(item, by: 1)
                }
                .accessibilityLabel("다음 쪽으로 옮기기")
                // 대표(☆) · 빼기(✕)는 사진 모서리 손잡이에 있어요
            } else {
                let position = editor.readingPosition(of: item)
                barButton("chevron.left", "앞으로", enabled: position.index > 0) { await editor.moveInOrder(item, by: -1) }
                    .accessibilityLabel("앞 칸과 자리 바꾸기")
                barButton("chevron.right", "뒤로", enabled: position.index < position.count - 1) {
                    await editor.moveInOrder(item, by: 1)
                }
                .accessibilityLabel("뒤 칸과 자리 바꾸기")
                if item.media.type == .image {
                    barButton(item.isCover ? "star.fill" : "star", "대표", active: item.isCover) { await editor.makeCover(item) }
                        .accessibilityLabel(item.isCover ? "대표 사진이에요" : "대표 사진으로 정하기")
                }
                barButton("trash", "빼기", tint: Color(hex: "#FFB4AC")) { confirmRemove = item }
            }
        }
        .padding(4)
        // 도구 줄 빈 곳을 눌러도 아래 쪽이 눌려 선택이 풀리지 않게 (바탕에만 걸어 버튼은 그대로)
        .background(Capsule().fill(Color(hex: "#3B2A1E").opacity(0.94)).onTapGesture {})
        .overlay(Capsule().stroke(Color(hex: "#FFF6E8").opacity(0.6), lineWidth: 1.5).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
        .disabled(editor.saveState == .saving)
        .fixedSize()
    }

    private func barButton(_ symbol: String, _ title: String, active: Bool = false, enabled: Bool = true,
                           tint: Color = Color(hex: "#FFF6E8"), action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                Text(title).font(.egBody(12, .bold))
            }
            .foregroundStyle(active ? Color(hex: "#3B2A1E") : tint)
            .padding(.horizontal, 9)
            .frame(height: 32)
            .background(Capsule().fill(active ? Color(hex: "#F9D58C") : .clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }

    /// 도구 줄 자리 — 쪽 안에서만. 자유 배치는 사진 위아래 손잡이를 피해요
    private func toolbarPosition(around rect: CGRect, in size: CGSize) -> CGPoint {
        let w = toolbarSize.width, h = toolbarSize.height
        let below = editor.isFreeLayout ? 30.0 : 8.0
        let above = editor.isFreeLayout ? 46.0 : 8.0
        let x = min(max(rect.midX, w / 2 + 4), size.width - w / 2 - 4)
        let y: CGFloat
        if rect.maxY + below + h <= size.height {
            y = rect.maxY + below + h / 2
        } else if rect.minY - above - h >= 0 {
            y = rect.minY - above - h / 2
        } else {
            y = min(rect.maxY - h / 2 - 10, size.height - h / 2 - 4)
        }
        return CGPoint(x: x, y: y)
    }

    /// 캡션 입력 — 키보드 바로 위에 떠요. 다 쓰면 완료 · 키보드 내리기 · 다른 곳 누르기로 저장
    private func captionBar(_ item: ArchiveItem) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            VStack(alignment: .trailing, spacing: 4) {
                TextField(editor.theme == .book ? "이 쪽의 이야기" : "캡션을 적어 보세요", text: $caption, axis: .vertical)
                    .font(.egBody(15))
                    .lineLimit(1...3)
                    .focused($captionFocused)
                    .submitLabel(.done)
                    .onChange(of: caption) { _, text in
                        if text.count > ArchiveLayoutLimit.caption {
                            caption = String(text.prefix(ArchiveLayoutLimit.caption))
                        }
                        if text.contains("\n") {
                            caption = text.replacingOccurrences(of: "\n", with: "")
                            captionFocused = false
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(.white))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(ink.opacity(0.5), lineWidth: 1.5))
                Text("\(caption.count)/\(ArchiveLayoutLimit.caption)")
                    .font(.egBody(11))
                    .foregroundStyle(ink.opacity(0.6))
                    .monospacedDigit()
            }
            Button("완료") { captionFocused = false }
                .buttonStyle(.eg(.confirm, size: .small))
                .padding(.bottom, 20)
        }
        .padding(EdgeInsets(top: 12, leading: 16, bottom: 10, trailing: 16))
        .background(panel)
        .overlay(alignment: .top) { Rectangle().fill(ink).frame(height: 2) }
        .onAppear { captionFocused = true }
    }

    // MARK: - 스티커 서랍

    private var stickerDrawer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("스티커")
                    .font(.egDisplay(18))
                    .foregroundStyle(Color(hex: "#3B2A1E"))
                Text("\(ArchiveSticker.allCases.count)종 · 새 스티커가 계속 추가돼요")
                    .font(.egBody(12))
                    .foregroundStyle(ink.opacity(0.75))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { editor.toggleStickerDrawer() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Color(hex: "#4A3426"))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(hex: "#FFFAF2")))
                        .overlay(Circle().stroke(ink, lineWidth: 2))
                        .background(Circle().fill(ink).offset(y: 3))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("스티커 닫기")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(ArchiveSticker.allCases) { sticker in
                    Button { Task { await editor.addSticker(sticker) } } label: {
                        VStack(spacing: 4) {
                            PixelArt(sticker.imageName)
                                .frame(width: sticker.naturalSize.width * 1.6, height: sticker.naturalSize.height * 1.6)
                                .frame(height: 36)
                            Text(sticker.name)
                                .font(.egBody(11, .bold))
                                .foregroundStyle(Color(hex: "#4A3426"))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(hex: "#FFFAF2")))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: "#E2D3C1"), lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(sticker.name) 붙이기")
                }
            }
            .disabled(editor.saveState == .saving)
            Text("누르면 페이지 가운데에 붙어요. 끌어서 원하는 곳으로 옮기세요.")
                .font(.egBody(12))
                .foregroundStyle(ink.opacity(0.75))
                .multilineTextAlignment(.center)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18).fill(panel))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(ink, lineWidth: 2))
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: - 아래 버튼

    @ViewBuilder
    private var bottomBar: some View {
        HStack(spacing: 10) {
            if editor.isPreviewing {
                Button("취소") { editor.cancelAutoArrange() }
                    .buttonStyle(.eg(.secondary))
                Button("이대로 적용하기") { Task { await editor.applyAutoArrange() } }
                    .buttonStyle(.eg(.confirm, fullWidth: true))
            } else {
                PhotosPicker(selection: $picked, maxSelectionCount: MediaLimit.batch,
                             selectionBehavior: .ordered, matching: .any(of: [.images, .videos]),
                             preferredItemEncoding: .current) {
                    Text("+ 사진·영상")
                }
                .buttonStyle(.eg(.primary, size: .small, fullWidth: true))
                .disabled(archive.upload.isRunning)
                .accessibilityHint("한 번에 \(MediaLimit.batch)개까지 고를 수 있어요")
                Button {
                    saveCaption()
                    editor.toggleStickerDrawer()
                } label: {
                    HStack(spacing: 4) {
                        PixelArt(ArchiveSticker.heart.imageName).frame(width: 18, height: 15)
                        Text("스티커")
                    }
                }
                .buttonStyle(.eg(editor.showsStickerDrawer ? .confirm : .secondary, size: .small))
                .accessibilityAddTraits(editor.showsStickerDrawer ? .isSelected : [])
                Button("자동 배치") {
                    saveCaption()
                    editor.startAutoArrange()
                }
                .buttonStyle(.eg(.secondary, size: .small))
                .disabled(archive.items.count < 2 || editor.saveState == .saving)
            }
        }
        .padding(EdgeInsets(top: 10, leading: 16, bottom: 12, trailing: 16))
        .background(panel.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(ink).frame(height: 2) }
    }

    private func saveCaption() {
        captionFocused = false
        guard let item = editor.selected else { return }
        let text = caption
        Task { await editor.saveCaption(item, text) }
    }
}

// MARK: - 자유 배치 (폴라로이드 · 스크랩북)

private struct FreeLayoutCanvas: View {
    let editor: ArchiveEditModel
    let page: ArchivePage
    let designKey: String
    let size: CGSize
    var onRemove: (ArchiveItem) -> Void

    var body: some View {
        let scale = size.width / ArchivePaging.designWidth
        ZStack(alignment: .topLeading) {
            ArchivePageView(page: page, pageCount: editor.pages.count, theme: editor.theme,
                            designKey: designKey, startDate: nil, backgroundOnly: true, onOpen: { _ in })
                .contentShape(Rectangle())
                .onTapGesture { editor.clearSelection() }
            ForEach(Array(page.items.enumerated()), id: \.element.id) { index, item in
                FreeItem(editor: editor, item: item, index: index, designKey: designKey,
                         size: size, scale: scale, onRemove: onRemove)
                    .zIndex(item.itemId == editor.selectedId ? 1 : 0)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

// MARK: - 스티커 층 (모든 테마)

private struct StickerEditLayer: View {
    let editor: ArchiveEditModel
    let decorations: [ArchiveDecoration]
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 빈 곳은 아래 쪽으로 통과 — 스티커만 만질 수 있어요
            Color.clear.allowsHitTesting(false)
            ForEach(decorations) { decoration in
                if decoration.sticker != nil {
                    FreeSticker(editor: editor, decoration: decoration, size: size)
                        .zIndex(decoration.decorationId == editor.selectedStickerId ? 1 : 0)
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

private struct FreeSticker: View {
    let editor: ArchiveEditModel
    let decoration: ArchiveDecoration
    let size: CGSize

    @State private var start: ArchiveLayout?

    private let blue = Color(hex: "#3E7CB1")
    private var isSelected: Bool { editor.selectedStickerId == decoration.decorationId }

    var body: some View {
        let layout = editor.stickerLayout(of: decoration)
        let width = layout.width * size.width
        let height = layout.height * size.height
        PixelArt(decoration.sticker?.imageName ?? "")
            .frame(width: width, height: height)
            .shadow(color: Color(hex: "#2E1D12").opacity(0.25), radius: 0, y: 2)
            .contentShape(Rectangle().inset(by: -8))
            .overlay {
                if isSelected {
                    Rectangle()
                        .strokeBorder(blue, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                        .padding(-5)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) { if isSelected { removeHandle } }
            .overlay(alignment: .bottomTrailing) { if isSelected { resizeHandle(layout) } }
            .overlay(alignment: .top) { if isSelected { rotateHandle(layout) } }
            .onTapGesture { editor.selectSticker(isSelected ? nil : decoration) }
            .gesture(moveGesture(layout))
            .rotationEffect(.degrees(layout.rotation))
            .offset(x: layout.x * size.width, y: layout.y * size.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(decoration.sticker?.name ?? "") 스티커")
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { editor.selectSticker(decoration) }
    }

    private var removeHandle: some View {
        Image(systemName: "xmark")
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(Color(hex: "#E07A72")))
            .overlay(Circle().stroke(Color(hex: "#5A3E2B"), lineWidth: 2))
            // 스티커가 작아서 손잡이 누르는 자리는 스티커 바깥에만 둬요
            .frame(width: 34, height: 34, alignment: .bottomTrailing)
            .contentShape(Rectangle())
            .offset(x: -34, y: -34)
            .onTapGesture { Task { await editor.removeSticker(decoration) } }
            .accessibilityHidden(true)
    }

    private func resizeHandle(_ layout: ArchiveLayout) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(.white)
            .frame(width: 14, height: 14)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(blue, lineWidth: 3))
            .padding(4)
            .frame(width: 34, height: 34, alignment: .topLeading)
            .contentShape(Rectangle())
            .offset(x: 34, y: 34)
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(FreeItem.space))
                    .onChanged { value in
                        let base = start ?? layout
                        if start == nil { start = layout }
                        let ratio = base.height / max(base.width, 0.001)
                        let radians = -base.rotation * .pi / 180
                        let dx = value.translation.width * cos(radians) - value.translation.height * sin(radians)
                        var width = base.width + dx / size.width
                        width = min(max(width, ArchiveStickerSize.minSide), ArchiveStickerSize.maxSide)
                        var next = base
                        next.width = width
                        next.height = width * ratio
                        editor.liveSticker[decoration.decorationId] = clamped(next)
                    }
                    .onEnded { _ in commit() }
            )
            .accessibilityHidden(true)
    }

    private func rotateHandle(_ layout: ArchiveLayout) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(.white)
                .frame(width: 16, height: 16)
                .overlay(Circle().stroke(blue, lineWidth: 3))
            Rectangle().fill(blue).frame(width: 2, height: 12)
        }
        .frame(width: 40, height: 40, alignment: .top)
        .contentShape(Rectangle())
        .offset(y: -40)
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(FreeItem.space))
                .onChanged { value in
                    let base = start ?? layout
                    if start == nil { start = layout }
                    let center = CGPoint(x: (base.x + base.width / 2) * size.width,
                                         y: (base.y + base.height / 2) * size.height)
                    var angle = atan2(value.location.y - center.y, value.location.x - center.x) * 180 / .pi + 90
                    if angle > 180 { angle -= 360 }
                    if abs(angle) < 4 { angle = 0 }
                    var next = base
                    next.rotation = (angle * 10).rounded() / 10
                    editor.liveSticker[decoration.decorationId] = next
                }
                .onEnded { _ in commit() }
        )
        .accessibilityHidden(true)
    }

    private func moveGesture(_ layout: ArchiveLayout) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(FreeItem.space))
            .onChanged { value in
                if start == nil {
                    start = layout
                    editor.selectSticker(decoration)
                }
                guard let base = start else { return }
                var next = base
                next.x = base.x + value.translation.width / size.width
                next.y = base.y + value.translation.height / size.height
                editor.liveSticker[decoration.decorationId] = clamped(next)
            }
            .onEnded { _ in commit() }
    }

    /// 쪽 밖으로 나가지 않게 (서버는 0 ~ 1만 받아요)
    private func clamped(_ layout: ArchiveLayout) -> ArchiveLayout {
        var next = layout
        next.width = min(next.width, 1)
        next.height = min(next.height, 1)
        next.x = ArchiveStickerSize.rounded(min(max(next.x, 0), 1 - next.width))
        next.y = ArchiveStickerSize.rounded(min(max(next.y, 0), 1 - next.height))
        next.width = ArchiveStickerSize.rounded(next.width)
        next.height = ArchiveStickerSize.rounded(next.height)
        return next
    }

    private func commit() {
        start = nil
        guard let layout = editor.liveSticker[decoration.decorationId] else { return }
        Task { await editor.commitSticker(decoration, layout) }
    }
}

private struct FreeItem: View {
    static let space = "editCanvas"

    let editor: ArchiveEditModel
    let item: ArchiveItem
    let index: Int
    let designKey: String
    let size: CGSize
    let scale: CGFloat
    var onRemove: (ArchiveItem) -> Void

    @State private var start: ArchiveLayout?

    private var isSelected: Bool { editor.selectedId == item.itemId }
    private var isPolaroid: Bool { editor.theme == .polaroid }

    var body: some View {
        let layout = editor.layout(of: item, at: index)
        let width = layout.width * size.width
        let height = cardHeight(layout)
        card(layout: layout, width: width)
            .frame(width: width, height: height, alignment: .topLeading)
            .contentShape(Rectangle()) // 손잡이는 틀 밖에 있어서 겉 모양은 사진에만
            .overlay { if isSelected { SelectionOutline(inset: -6) } }
            .overlay(alignment: .topLeading) { if isSelected { removeHandle } }
            .overlay(alignment: .topTrailing) { if isSelected { coverHandle } }
            .overlay(alignment: .bottomTrailing) { if isSelected { resizeHandle(layout) } }
            .overlay(alignment: .top) { if isSelected { rotateHandle(layout) } }
            .onTapGesture { editor.select(item) }
            .gesture(moveGesture(layout))
            .rotationEffect(.degrees(layout.rotation))
            .offset(x: layout.x * size.width, y: layout.y * size.height)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.caption ?? (item.media.type == .video ? "영상" : "사진"))
            .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { editor.select(item) }
    }

    @ViewBuilder
    private func card(layout: ArchiveLayout, width: CGFloat) -> some View {
        if isPolaroid {
            PolaroidCard(item: item, frame: PolaroidFrame(designKey: designKey), width: width, scale: scale)
        } else {
            ScrapCard(item: item, tape: ScrapTape(designKey: designKey), width: width,
                      photoHeight: layout.height * size.height, scale: scale)
        }
    }

    /// 화면에서 차지하는 높이(pt) — 폴라로이드는 틀 비율, 스크랩북은 사진 높이
    private func cardHeight(_ layout: ArchiveLayout) -> CGFloat {
        isPolaroid ? layout.width * size.width / PolaroidFrame.aspectRatio : layout.height * size.height
    }

    // MARK: 손잡이

    private var removeHandle: some View {
        handle(systemName: "xmark", fill: Color(hex: "#E07A72"), foreground: .white)
            .offset(x: -16, y: -16)
            .onTapGesture { onRemove(item) }
            .accessibilityHidden(true)
    }

    private var coverHandle: some View {
        handle(systemName: item.isCover ? "star.fill" : "star", fill: Color(hex: "#F9D58C"),
               foreground: Color(hex: "#3B2A1E"))
            .offset(x: 16, y: -16)
            .opacity(item.media.type == .image ? 1 : 0)
            .onTapGesture { Task { await editor.makeCover(item) } }
            .accessibilityHidden(true)
    }

    private func resizeHandle(_ layout: ArchiveLayout) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(.white)
            .frame(width: 18, height: 18)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(hex: "#C2554B"), lineWidth: 2.5))
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
            .offset(x: 14, y: 14)
            .highPriorityGesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                    .onChanged { value in
                        let base = start ?? layout
                        if start == nil { start = layout }
                        let ratio = base.height / max(base.width, 0.01)
                        // 돌아간 사진이면 끈 방향을 사진 축으로 돌려서 — 오른쪽 아래로 끌면 커져요
                        let radians = -base.rotation * .pi / 180
                        let dx = value.translation.width * cos(radians) - value.translation.height * sin(radians)
                        var width = base.width + dx / size.width
                        width = min(max(width, ArchiveLayoutLimit.minWidth), ArchiveLayoutLimit.maxWidth)
                        var next = base
                        next.width = width
                        next.height = isPolaroid
                            ? width * size.width / PolaroidFrame.aspectRatio / size.height
                            : width * ratio
                        editor.live[item.itemId] = clamped(next)
                    }
                    .onEnded { _ in commit() }
            )
            .accessibilityHidden(true)
    }

    private func rotateHandle(_ layout: ArchiveLayout) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(.white)
                .frame(width: 20, height: 20)
                .overlay(Circle().stroke(Color(hex: "#C2554B"), lineWidth: 2.5))
                .overlay(Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color(hex: "#C2554B")))
            Rectangle().fill(Color(hex: "#C2554B")).frame(width: 2, height: 16)
        }
        .frame(width: 44, height: 44, alignment: .top)
        .contentShape(Rectangle())
        .offset(y: -46)
        .highPriorityGesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(Self.space))
                .onChanged { value in
                    let base = start ?? layout
                    if start == nil { start = layout }
                    let center = CGPoint(x: base.x * size.width + base.width * size.width / 2,
                                         y: base.y * size.height + cardHeight(base) / 2)
                    var angle = atan2(value.location.y - center.y, value.location.x - center.x) * 180 / .pi + 90
                    if angle > 180 { angle -= 360 }
                    if abs(angle) < 4 { angle = 0 }
                    var next = base
                    next.rotation = (angle * 10).rounded() / 10
                    editor.live[item.itemId] = next
                }
                .onEnded { _ in commit() }
        )
        .accessibilityHidden(true)
    }

    private func handle(systemName: String, fill: Color, foreground: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 11, weight: .heavy))
            .foregroundStyle(foreground)
            .frame(width: 24, height: 24)
            .background(Circle().fill(fill))
            .overlay(Circle().stroke(Color(hex: "#5A3E2B"), lineWidth: 2))
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
    }

    // MARK: 옮기기

    private func moveGesture(_ layout: ArchiveLayout) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                if start == nil {
                    start = layout
                    editor.select(item)
                }
                guard let base = start else { return }
                var next = base
                next.x = base.x + value.translation.width / size.width
                next.y = base.y + value.translation.height / size.height
                editor.live[item.itemId] = clamped(next)
            }
            .onEnded { _ in commit() }
    }

    /// 쪽 밖으로 나가지 않게
    private func clamped(_ layout: ArchiveLayout) -> ArchiveLayout {
        var next = layout
        let height = cardHeight(layout) / size.height
        next.x = min(max(next.x, 0), max(0, 1 - next.width))
        next.y = min(max(next.y, 0), max(0, 1 - height))
        next.x = (next.x * 1000).rounded() / 1000
        next.y = (next.y * 1000).rounded() / 1000
        next.width = (next.width * 1000).rounded() / 1000
        next.height = (next.height * 1000).rounded() / 1000
        return next
    }

    private func commit() {
        start = nil
        guard let layout = editor.live[item.itemId] else { return }
        Task { await editor.commitLayout(item, layout) }
    }
}
