//
//  ArchiveListView.swift
//  evergarden
//
//  나의 아카이브 · ARCH-03 · ARCH-04 — 디자인 캔버스 '4 아카이브 › Archive'
//  - 위: 제목 + '새 아카이브', 검색창(이름 또는 "2026.12"처럼 연·월), 테마 필터
//  - 아래: 나무 책장. 테마마다 한 칸 — 책은 책등, 폴라로이드는 사진 카드, 앨범은 앞표지, 스크랩북은 코르크 카드
//  - 공동 편집 중이면 초록 배지, 끝났으면 '종료 · 보기만'
//
import PhotosUI
import SwiftUI

struct ArchiveListView: View {
    @State private var model: ArchiveListModel
    @State private var toast: EGToast?
    @State private var path: [ArchiveSummary] = []
    @State private var query = ""
    @State private var showCreate = false

    init(model: ArchiveListModel = ArchiveListModel()) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 10) {
                header
                EGSearchField(text: $query, placeholder: "이름이나 여행 기간(2026.12)으로 찾기")
                    .padding(.horizontal, 20)
                filters
                content
            }
            .padding(.top, 12)
            .egPixelBackground(.archive)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ArchiveSummary.self) { archive in
                // 상세 화면은 6단계에서 테마별로 만들어요
                ArchiveDetailPlaceholder(archive: archive)
            }
        }
        .egToast($toast)
        .fullScreenCover(isPresented: $showCreate) {
            ArchiveCreateView { detail in
                // 만든 아카이브로 바로 들어감 (목록은 돌아올 때 새로 받음)
                model.insert(detail.summary)
                path.append(detail.summary)
            }
        }
        .task { await model.loadIfNeeded() }
        // 상세에서 돌아오면 새로 받음 (사진 주소가 1시간 뒤 만료돼요)
        .onChange(of: path) { _, newPath in
            if newPath.isEmpty { Task { await model.reload() } }
        }
        // 글자를 멈추고 잠깐 뒤에 검색
        .task(id: query) {
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            await model.search(text: query)
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                PixelArt("pixel_icon_archive").frame(height: 28)
                Text("나의 아카이브")
                    .font(.egScreenTitle)
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            Button("+ 새 아카이브") { showCreate = true }
            .buttonStyle(.eg(.primary, size: .small))
        }
        .padding(.horizontal, 20)
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                EGChip("전체", style: model.themeFilter == nil ? .filterOn : .filterOff) { model.themeFilter = nil }
                ForEach(ArchiveTheme.allCases) { theme in
                    EGChip(theme.name, style: model.themeFilter == theme ? .filterOn : .filterOff) {
                        model.themeFilter = theme
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: - 본문

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()

        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.reload() } })
            }

        case .loaded where model.archives.isEmpty:
            ScrollView {
                EGEmptyStateView(title: "아직 아카이브가 없어요",
                                 message: "여행 사진을 모아\n책이나 앨범으로 꾸며 보세요.") {
                    Button("+ 새 아카이브") { showCreate = true }
                        .buttonStyle(.eg(.primary, size: .small))
                }
                .containerRelativeFrame(.vertical) { height, _ in height * 0.8 }
            }
            .refreshable { await model.reload() }

        case .loaded:
            bookcase
        }
    }

    /// 나무 책장
    private var bookcase: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if model.searchQuery != nil { searchSummary }
                ForEach(model.shelves) { theme in
                    let items = model.archives(in: theme)
                    // 검색 중엔 결과가 있는 칸만
                    if model.searchQuery == nil || !items.isEmpty {
                        ArchiveShelf(theme: theme, archives: items)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 120) // 하단 탭 바 높이만큼
        }
        .refreshable { await model.reload() }
        .scrollDismissesKeyboard(.immediately)
        .background {
            Color(hex: "#B98456")
                .archiveTiled(ArchiveBackdrop.shelf.imageName)
                .ignoresSafeArea(edges: .bottom)
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18, style: .continuous))
        .overlay {
            UnevenRoundedRectangle(topLeadingRadius: 18, topTrailingRadius: 18, style: .continuous)
                .stroke(Color(hex: "#6B4429"), lineWidth: 3)
                .ignoresSafeArea(edges: .bottom)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .ignoresSafeArea(edges: .bottom)
    }

    /// 검색 중일 때 책장 맨 위 한 줄
    @ViewBuilder
    private var searchSummary: some View {
        let count = model.visible.filter { model.themeFilter == nil || $0.theme == model.themeFilter }.count
        Group {
            if model.isSearching && model.searchResults.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().tint(Color(hex: "#FFF1DC"))
                    Text("찾는 중…")
                }
            } else if let error = model.searchError {
                Text(error.code == .invalidDateRange ? "기간을 다시 확인해 주세요" : error.userMessage)
            } else if let query = model.searchQuery {
                VStack(alignment: .leading, spacing: 4) {
                    Text("‘\(query.keyword)’ 아카이브 \(count)개")
                    if let period = query.periodLabel {
                        Text("이름과 \(period) 여행 기간으로 찾았어요. 기간은 사진의 촬영 날짜로 정해져요.")
                            .font(.egBody(12))
                            .foregroundStyle(Color(hex: "#F3DFC5"))
                    } else if count == 0 {
                        Text("이름 일부로 찾아요. \"2026.12\"처럼 쓰면 여행 기간으로도 찾아요.")
                            .font(.egBody(12))
                            .foregroundStyle(Color(hex: "#F3DFC5"))
                    }
                }
            }
        }
        .font(.egBody(14, .bold))
        .foregroundStyle(Color(hex: "#FFF1DC"))
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 책장 한 칸

private struct ArchiveShelf: View {
    let theme: ArchiveTheme
    let archives: [ArchiveSummary]

    private static let board = Color(hex: "#6B4429")
    private static let ledge = Color(hex: "#8A5A36")
    private static let ledgeLine = Color(hex: "#4A2F1E")
    private static let label = Color(hex: "#FFF1DC")
    private static let subLabel = Color(hex: "#F3DFC5")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(theme.name)
                    .font(.egDisplay(17, relativeTo: .headline))
                    .foregroundStyle(Self.label)
                Text(theme.rawValue)
                    .font(.egBody(12))
                    .foregroundStyle(Self.subLabel)
                    .accessibilityHidden(true)
                if !archives.isEmpty {
                    Text("\(archives.count)")
                        .font(.egBody(12, .bold))
                        .foregroundStyle(Self.subLabel)
                }
            }
            .padding(.horizontal, 4)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: theme == .book ? 6 : 12) {
                    if archives.isEmpty {
                        emptySlot
                    }
                    ForEach(archives) { archive in
                        NavigationLink(value: archive) { item(archive) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(ArchiveShelfItem.label(archive))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, theme == .book ? 14 : 12)
                .padding(.bottom, theme == .book ? 0 : 8)
                .frame(minHeight: theme == .book ? 150 : nil, alignment: .bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8).fill(Self.board))

            // 선반 받침
            Rectangle()
                .fill(Self.ledge)
                .frame(height: 12)
                .overlay(alignment: .top) { Rectangle().fill(Self.ledgeLine).frame(height: 3) }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4))
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func item(_ archive: ArchiveSummary) -> some View {
        switch theme {
        case .book: BookSpineItem(archive: archive)
        case .polaroid: PolaroidItem(archive: archive)
        case .album: AlbumItem(archive: archive)
        case .scrapbook: ScrapbookItem(archive: archive)
        }
    }

    private var emptySlot: some View {
        Text("아직 \(theme.name)\(theme.hasFinalConsonant ? "이" : "가") 없어요")
            .font(.egBody(13, .bold))
            .foregroundStyle(Self.subLabel)
            .frame(width: 200, height: theme == .book ? 110 : 96)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: "#D9B88F"), style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
            .padding(.bottom, theme == .book ? 10 : 0)
    }
}

private extension ArchiveTheme {
    /// 받침 — "책이" / "앨범이" / "폴라로이드가" / "스크랩북이"
    var hasFinalConsonant: Bool {
        guard let last = name.unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return false }
        return (last.value - 0xAC00) % 28 != 0
    }
}

// MARK: - 책장 위 물건들

enum ArchiveShelfItem {
    /// 화면 읽기용 — "부산 바다 산책, 2026.12.19 – 12.20, 사진 12장, 공동 편집 중"
    static func label(_ archive: ArchiveSummary) -> String {
        var parts = [archive.title]
        if let period = ArchiveFormatting.period(archive.startDate, archive.endDate) { parts.append(period) }
        parts.append("사진 \(archive.itemCount)장")
        switch archive.collaborationStatus {
        case .open: parts.append("공동 편집 중")
        case .closed: parts.append("공동 편집 종료, 보기만 가능")
        case .none: break
        }
        if archive.myRole == .editor { parts.append("초대받은 아카이브") }
        return parts.joined(separator: ", ")
    }

    /// 같은 아카이브는 늘 같은 값 (책 높이 · 카드 기울기)
    static func wobble(_ archive: ArchiveSummary, _ values: [Double]) -> Double {
        values[Int(archive.archiveId.magnitude % UInt64(values.count))]
    }
}

/// 공동 편집 표시 — 진행 중: 초록 동그라미, 끝남: '종료 · 보기만'
private struct CollabMark: View {
    let status: CollaborationStatus

    var body: some View {
        switch status {
        case .open:
            Image(systemName: "person.2.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Color(hex: "#22331C"))
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.EG.green))
                .overlay(Circle().strokeBorder(Color(hex: "#2E1D12"), lineWidth: 2))
        case .closed:
            Text("종료 · 보기만")
                .font(.egBody(10, .bold))
                .foregroundStyle(Color.EG.textTitle)
                .padding(.horizontal, 6)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#FFF1DC")))
        case .none:
            EmptyView()
        }
    }
}

/// 책 — 표지와 짝인 책등에 제목을 세로로
private struct BookSpineItem: View {
    let archive: ArchiveSummary

    var body: some View {
        let cover = ArchiveCover(designKey: archive.designKey)
        let height = ArchiveShelfItem.wobble(archive, [132, 118, 126, 110, 122])
        Image(cover.spineImageName)
            .resizable()
            .interpolation(.none)
            .frame(width: 46, height: height)
            .overlay {
                VerticalTitle(text: archive.title, maxLines: Int((height - 46) / 13))
                    .foregroundStyle(cover.textColor)
                    .padding(.top, 14)
                    .padding(.bottom, 30)
            }
            .overlay(alignment: .topTrailing) {
                if archive.collaborationStatus == .open {
                    CollabMark(status: .open).offset(x: 9, y: -9)
                }
            }
            .opacity(archive.collaborationStatus == .closed ? 0.85 : 1)
    }
}

/// 한 글자씩 세로로 — 넘치면 마지막 칸을 '…'로
private struct VerticalTitle: View {
    let text: String
    let maxLines: Int

    var body: some View {
        let chars = Array(text.replacingOccurrences(of: " ", with: "")).map(String.init)
        let shown = chars.count > maxLines ? Array(chars.prefix(max(maxLines - 1, 1))) + ["⋮"] : chars
        VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, char in
                Text(char)
                    .font(.egDisplay(12, relativeTo: .caption))
                    .frame(height: 13)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 0, y: 1)
        .accessibilityHidden(true)
    }
}

/// 사진 한 장 (S3 주소). 없거나 못 불러오면 무늬
private struct ArchiveThumb: View {
    let url: URL?
    var placeholder: Color = Color.EG.surfaceMuted

    var body: some View {
        // 받은 크기를 그대로 쓰고 그 안에서 자름 — scaledToFill 사진이 바깥 .frame보다 커지지 않게
        Color.clear
            .overlay {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder.overlay {
                            Image(systemName: "photo")
                                .font(.system(size: 18))
                                .foregroundStyle(Color.EG.lineDashed)
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// 폴라로이드 — 고른 틀 안에 대표 사진, 아래 여백에 제목
private struct PolaroidItem: View {
    let archive: ArchiveSummary

    var body: some View {
        let frame = PolaroidFrame(designKey: archive.designKey)
        let width: CGFloat = 96
        let height = width / PolaroidFrame.aspectRatio
        let hole = PolaroidFrame.photoHole
        ZStack(alignment: .topLeading) {
            ArchiveThumb(url: archive.coverImageUrl)
                .frame(width: width * hole.width, height: height * hole.height)
                .offset(x: width * hole.minX, y: height * hole.minY)
            PixelArt(frame.imageName).frame(width: width, height: height)
            Text(archive.title)
                .font(.egBody(11, .bold))
                .foregroundStyle(Color.EG.textTitle)
                .lineLimit(1)
                .frame(width: width - 12)
                .offset(x: 6, y: height * (hole.maxY) + 2)
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if archive.collaborationStatus == .open { CollabMark(status: .open).offset(x: 8, y: -8) }
        }
        .overlay(alignment: .bottom) {
            if archive.collaborationStatus == .closed { CollabMark(status: .closed).offset(y: 10) }
        }
        .rotationEffect(.degrees(ArchiveShelfItem.wobble(archive, [-3, 2, -1, 3])))
        .padding(.vertical, 4)
    }
}

/// 앨범 — 앞표지 그림 + 제목
private struct AlbumItem: View {
    let archive: ArchiveSummary

    var body: some View {
        let cover = ArchiveCover(designKey: archive.designKey)
        VStack(spacing: 4) {
            PixelArt(cover.imageName)
                .frame(width: 96)
                .shadow(color: Color(hex: "#2E1D12").opacity(0.35), radius: 0, y: 3)
                .overlay(alignment: .topTrailing) {
                    if archive.collaborationStatus == .open { CollabMark(status: .open).offset(x: 8, y: -8) }
                }
            Text(archive.title)
                .font(.egBody(12, .bold))
                .foregroundStyle(Color(hex: "#FFF1DC"))
                .lineLimit(1)
            if archive.collaborationStatus == .closed { CollabMark(status: .closed) }
        }
        .frame(width: 104)
    }
}

/// 스크랩북 — 코르크 카드에 기울어진 대표 사진, 고른 테이프, 제목 딱지
private struct ScrapbookItem: View {
    let archive: ArchiveSummary

    var body: some View {
        let tape = ScrapTape(designKey: archive.designKey)
        ZStack(alignment: .bottomLeading) {
            Color(hex: "#A89277").archiveTiled(ArchiveBackdrop.cork.imageName)
            ArchiveThumb(url: archive.coverImageUrl, placeholder: Color(hex: "#FFFDF8"))
                .frame(width: 64, height: 54)
                .border(Color(hex: "#FFFDF8"), width: 3)
                .rotationEffect(.degrees(-6))
                .position(x: 14 + 32, y: 10 + 27)
            PixelArt(tape.imageName)
                .frame(width: 40)
                .rotationEffect(.degrees(-12))
                .position(x: 30 + 17, y: 10)
            VStack(alignment: .leading, spacing: 3) {
                if archive.collaborationStatus == .closed { CollabMark(status: .closed) }
                Text(archive.title)
                    .font(.egBody(12, .bold))
                    .foregroundStyle(Color(hex: "#FFF1DC"))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: "#4A2F1E")))
            }
            .padding(8)
        }
        .frame(width: 132, height: 110)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: "#2E1D12"), lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            if archive.collaborationStatus == .open { CollabMark(status: .open).offset(x: 8, y: -8) }
        }
    }
}

// MARK: - 상세 자리 (6단계에서 테마별 상세로 바뀜)

/// 상세 화면(6단계)이 생기기 전 임시 화면 — 사진 넣기(5단계)를 여기서 확인해요
private struct ArchiveDetailPlaceholder: View {
    let archive: ArchiveSummary
    @Environment(\.dismiss) private var dismiss
    @State private var detail: ArchiveDetail?
    @State private var loadError: APIError?
    @State private var picked: [PhotosPickerItem] = []
    @State private var upload = ArchiveMediaUpload()
    @State private var lastPicked: [PhotosPickerItem] = []
    @State private var showCard = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
                Text(archive.title).font(.egDisplay(22)).lineLimit(1)
                Spacer()
                PhotosPicker(selection: $picked, maxSelectionCount: MediaLimit.batch,
                             selectionBehavior: .ordered, matching: .any(of: [.images, .videos]),
                             preferredItemEncoding: .current) {
                    Text("+ 사진 넣기")
                }
                .buttonStyle(.eg(.primary, size: .small))
                .disabled(upload.isRunning || detail?.isReadOnly == true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(archive.theme.name) · 사진 \(detail?.items.count ?? archive.itemCount)장 · 상세 화면은 곧 열려요")
                        .font(.egBody(12))
                        .foregroundStyle(Color.EG.textSecondary)
                    if let detail {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                            ForEach(detail.items) { item in
                                AsyncImage(url: item.media.previewUrl) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Color.EG.surfaceMuted
                                }
                                .frame(minWidth: 0, maxWidth: .infinity)
                                .aspectRatio(1, contentMode: .fit)
                                .clipped()
                                .overlay(alignment: .bottomTrailing) {
                                    if item.media.type == .video {
                                        Image(systemName: "video.fill").font(.system(size: 11))
                                            .foregroundStyle(.white).padding(5)
                                    }
                                }
                            }
                        }
                    } else if let loadError {
                        Text(loadError.userMessage).font(.egBody(13))
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 140)
            }
        }
        .foregroundStyle(Color.EG.textBody)
        .egPixelBackground(.archive)
        .overlay(alignment: .bottom) {
            if showCard {
                ArchiveUploadCard(upload: upload,
                                  onRetry: { start(lastPicked) },
                                  onClose: { showCard = false; upload.reset() })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showCard)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await load() }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            start(items)
        }
    }

    private func start(_ items: [PhotosPickerItem]) {
        lastPicked = items
        showCard = true
        Task {
            let needsCover = (detail?.coverImageUrl ?? archive.coverImageUrl) == nil
            let added = await upload.run(items, archiveId: archive.archiveId, needsCover: needsCover)
            if !added.isEmpty { await load() }
        }
    }

    private func load() async {
        do {
            detail = try await APIClient.shared.data(.archive(id: archive.archiveId))
            loadError = nil
        } catch let error as APIError {
            if error.kind != .cancelled { loadError = error }
        } catch {}
    }
}

// MARK: - 미리보기

#Preview("아카이브 책장") {
    let _ = EGFont.registerAll()
    func summary(_ id: Int64, _ title: String, _ theme: ArchiveTheme, _ key: String,
                 collab: CollaborationStatus = .none, role: CollaboratorRole = .owner,
                 start: DateOnly? = nil, end: DateOnly? = nil) -> ArchiveSummary {
        ArchiveSummary(archiveId: id, title: title, theme: theme, designKey: key, coverImageUrl: nil,
                       startDate: start, endDate: end, itemCount: 12, collaborationStatus: collab, myRole: role,
                       linkedTripId: nil, createdAt: .now)
    }
    return ArchiveListView(model: ArchiveListModel(preview: [
        summary(1, "부산 바다 산책", .book, "cover_sea", collab: .open,
                start: DateOnly(year: 2026, month: 12, day: 19), end: DateOnly(year: 2026, month: 12, day: 20)),
        summary(2, "경주 봄 소풍", .book, "cover_maple"),
        summary(3, "전주 한옥", .book, "cover_forest"),
        summary(4, "첫 제주", .book, "cover_night"),
        summary(5, "골목 산책", .polaroid, "polaroid_cream"),
        summary(6, "국밥 투어", .polaroid, "polaroid_mint"),
        summary(7, "제주 겨울 귤밭", .album, "cover_tangerine", collab: .closed, role: .editor),
        summary(8, "한라산 눈꽃", .album, "cover_snow"),
        summary(9, "2025 가을 기록", .scrapbook, "tape_pink"),
    ]))
}
