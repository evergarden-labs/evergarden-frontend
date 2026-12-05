//
//  CommunityView.swift
//  evergarden
//
//  커뮤니티 피드 (COMM-01 · COMM-02) — 디자인 캔버스 'CommunityFeed'
//  위: 제목 → 정렬(인기 · 최근 30일 / 최신) → 지역 칩(전체 · 골라 본 지역 · + 지역)
//  아래: 게시물 카드 (글쓴이 · 지역 · 시간 → 대표 사진 → 한마디 → 좋아요 · 댓글 수)
//
//  디자인의 '코스 · 아카이브' 배지는 피드 응답(PostSummary)에 공유 종류가 없어 빼 두었어요.
//  카드를 누르면 게시물 상세로, 오른쪽 위 연필로 게시물 쓰기 (올리면 맨 위에 붙고 그 글을 열어요).
//
import SwiftUI

struct CommunityView: View {
    @State private var model = CommunityFeedModel()
    @State private var toast: EGToast?
    @State private var showRegionPicker = false
    @State private var showCompose = false
    /// 상세로 가는 길. 글을 올리면 그 글을 바로 열어요
    @State private var path: [PostSummary] = []
    private var catalog: RegionCatalog { .shared }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                content
            }
            .egPixelBackground(.community)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: PostSummary.self) { post in
                PostDetailView(post: post,
                               onUpdate: { model.apply($0) },
                               onDelete: { id, byMe in
                                   model.remove(postId: id)
                                   if byMe { toast = EGToast("게시물을 삭제했어요") }
                               })
            }
        }
        .task {
            await model.loadIfNeeded()
            // 시군구 이름 앞에 시/도를 붙이려고 (실패해도 이름만 보여요)
            await catalog.loadIfNeeded()
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast)
        .fullScreenCover(isPresented: $showCompose) {
            PostComposeView { posted in
                let summary = posted.summary
                model.prepend(summary)
                toast = EGToast("게시물을 올렸어요")
                path.append(summary)
            }
        }
        .egSheet(isPresented: $showRegionPicker, title: "지역 고르기") {
            FeedRegionPicker { region in
                showRegionPicker = false
                Task { await model.select(region: region) }
            }
        }
    }

    // MARK: - 머리

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image("pixel_icon_community")
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
                    .frame(height: 28)
                    .accessibilityHidden(true)
                Text("커뮤니티")
                    .font(.egScreenTitle)
                    .foregroundStyle(Color.EG.textBody)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    showCompose = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.EG.textTitle)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.EG.buttonPrimary))
                        .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                        .background(Circle().fill(Color.EG.outline).offset(y: 3))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("게시물 쓰기")
            }

            SortTabs(selection: model.sort) { sort in
                Task { await model.select(sort: sort) }
            }

            regionChips
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var regionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                EGChip("전체", style: model.region == nil ? .filterOn : .filterOff) {
                    Task { await model.select(region: nil) }
                }
                ForEach(model.savedRegions) { region in
                    EGChip(catalog.displayName(region),
                           style: model.region?.code == region.code ? .filterOn : .filterOff) {
                        Task { await model.select(region: region) }
                    }
                    .contextMenu {
                        Button("칩에서 빼기", systemImage: "xmark") {
                            Task { await model.forget(region) }
                        }
                    }
                }
                EGChip("+ 지역", style: .suggestion) {
                    showRegionPicker = true
                }
                .accessibilityLabel("지역 고르기")
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    // MARK: - 목록

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.reload() } })
            }
        case .loaded:
            list
        }
    }

    /// 비었을 때도 스크롤 안에 둬서 당겨 새로고침이 돼요
    private var list: some View {
        ScrollView {
            if model.posts.isEmpty {
                EGEmptyStateView(title: emptyTitle, message: emptyMessage)
                    .containerRelativeFrame(.vertical) { height, _ in height * 0.8 }
            }
            LazyVStack(spacing: 14) {
                ForEach(model.posts) { post in
                    NavigationLink(value: post) {
                        PostCard(post: post, regionText: regionText(post))
                    }
                    .buttonStyle(.plain)
                    .task { await model.loadMoreIfNeeded(current: post) }
                }
                if model.isLoadingMore {
                    ProgressView()
                        .tint(Color.EG.textSecondary)
                        .padding(.vertical, 12)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 120) // 하단 탭 바에 가리지 않게
        }
        .refreshable { await model.reload() }
    }

    private var emptyTitle: String {
        if let region = model.region { return "\(catalog.displayName(region)) 이야기가 아직 없어요" }
        return model.sort == .popular ? "최근 30일 인기 글이 없어요" : "아직 올라온 글이 없어요"
    }

    private var emptyMessage: String {
        if model.region != nil { return "다른 지역을 골라 보거나 전체 피드를 둘러보세요." }
        return model.sort == .popular ? "최신 탭에서 지난 글을 볼 수 있어요." : "첫 여행 이야기를 기다리고 있어요."
    }

    /// "부산 해운대구" · 여러 곳이면 "부산 해운대구 외 2곳"
    private func regionText(_ post: PostSummary) -> String? {
        guard let first = post.regions.first else { return nil }
        let name = catalog.displayName(first)
        return post.regions.count > 1 ? "\(name) 외 \(post.regions.count - 1)곳" : name
    }
}

// MARK: - 정렬 탭

/// 디자인 '인기 · 최근 30일 / 최신' — 크림 판 안에 고른 쪽만 밝게
private struct SortTabs: View {
    let selection: PostSort
    let onSelect: (PostSort) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PostSort.allCases, id: \.self) { sort in
                let selected = sort == selection
                Button {
                    onSelect(sort)
                } label: {
                    Text(sort.label)
                        .font(.egDisplay(16))
                        .foregroundStyle(Color.EG.textTitle)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Capsule().fill(selected ? Color.EG.surface : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected, .isHeader] : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surfaceMuted))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }
}

// MARK: - 게시물 카드

struct PostCard: View {
    let post: PostSummary
    var regionText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            authorRow
            if let url = post.thumbnailUrl {
                thumbnail(url)
            }
            Text(post.content)
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textBody)
                .lineSpacing(4)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
            counts
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }

    private var authorRow: some View {
        HStack(spacing: 10) {
            MyProfileImage(url: post.author.profileImageUrl, size: 36, lineWidth: 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(post.author.nickname)
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
                Text([regionText, post.createdAt.egRelative()].compactMap { $0 }.joined(separator: " · "))
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    private func thumbnail(_ url: URL) -> some View {
        RemotePhoto(url: url)
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .accessibilityHidden(true)
    }

    private var counts: some View {
        HStack(spacing: 16) {
            HStack(spacing: 4) {
                Image(systemName: post.likedByMe ? "heart.fill" : "heart")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.EG.buttonDanger)
                Text("좋아요 \(post.likeCount)")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(post.likedByMe ? "좋아요 \(post.likeCount)개, 내가 좋아함" : "좋아요 \(post.likeCount)개")
            Text("댓글 \(post.commentCount)")
        }
        .font(.egBody(13))
        .foregroundStyle(Color.EG.textSecondary)
    }
}

// MARK: - 지역 고르기 시트

/// 검색칸이 비어 있으면 시/도 16곳을, 치면 시/도 · 시군구 검색 결과를 보여 줘요. 누르면 바로 골라요
private struct FeedRegionPicker: View {
    let onPick: (RegionSummary) -> Void
    @State private var query = ""
    private var catalog: RegionCatalog { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EGSearchField(text: $query, placeholder: "시·도나 시·군·구로 찾기")
            Group {
                switch catalog.phase {
                case .idle, .loading:
                    ProgressView()
                        .tint(Color.EG.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failed:
                    VStack(spacing: 10) {
                        Text("지역 목록을 불러오지 못했어요.")
                            .font(.egCaption)
                            .foregroundStyle(Color.EG.textSecondary)
                        Button("다시 시도") { Task { await catalog.loadIfNeeded() } }
                            .buttonStyle(.eg(.secondary, size: .small))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .loaded:
                    results
                }
            }
            .frame(height: 300)
        }
        .task { await catalog.loadIfNeeded() }
    }

    @ViewBuilder
    private var results: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = trimmed.isEmpty ? catalog.items.filter { $0.level == .sido } : catalog.search(trimmed)
        if found.isEmpty {
            Text("'\(trimmed.count > 12 ? String(trimmed.prefix(12)) + "…" : trimmed)'에 맞는 지역이 없어요.")
                .font(.egCaption)
                .foregroundStyle(Color.EG.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(found) { item in
                        Button {
                            onPick(item.summary)
                        } label: {
                            HStack {
                                Text(catalog.displayName(item.summary))
                                    .font(.egBody(15, .medium))
                                    .foregroundStyle(Color.EG.textBody)
                                Spacer()
                                Text(item.level == .sido ? "시·도" : "시·군·구")
                                    .font(.egCaptionSmall)
                                    .foregroundStyle(Color.EG.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if item.id != found.last?.id {
                            Divider().overlay(Color.EG.lineSoft)
                        }
                    }
                }
            }
            .egCard(.standard, padding: 0, radius: 16)
        }
    }
}
