//
//  PostComposeView.swift
//  evergarden
//
//  게시물 쓰기 (COMM-04) — 디자인 캔버스 'PostCompose'
//  위: 닫기 · 게시물 쓰기 · 올리기
//  무엇을 공유할까요?(코스 · 아카이브 · 둘 다) → 고른 코스 · 아카이브 카드(바꾸기) →
//  (코스 없이 올리면) 여행 지역 → 한마디 → 사진(10장까지) → 가져가면 어떻게 되는지 안내
//  올리면 닫히고 피드 맨 위에 붙은 뒤 그 게시물 상세로 가요
//  일정 상세의 공유 버튼으로 열면 그 코스를 골라 둔 채로 열려요
//
import PhotosUI
import SwiftUI

struct PostComposeView: View {
    let onPosted: (PostDetail) -> Void

    @State private var model: PostComposeModel
    @State private var toast: EGToast?
    @State private var askDiscard = false
    @State private var showCoursePicker = false
    @State private var showArchivePicker = false
    @FocusState private var contentFocused: Bool
    @Environment(\.dismiss) private var dismiss
    private var catalog: RegionCatalog { .shared }

    /// - course: 미리 골라 둘 코스 (일정 상세의 '코스 공유')
    init(course: TripSummary? = nil, onPosted: @escaping (PostDetail) -> Void) {
        _model = State(initialValue: PostComposeModel(course: course))
        self.onPosted = onPosted
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    label("무엇을 공유할까요?")
                    KindTabs(selection: $model.kind)
                    if model.kind.includesCourse { courseSlot }
                    if model.kind.includesArchive { archiveSlot }
                    if model.needsRegion { regionSection }
                    label("한마디").padding(.top, 4)
                    editor
                    photoSection
                    note
                    if let missing = model.missing, model.hasChanges {
                        Text(missing)
                            .font(.egCaption)
                            .foregroundStyle(Color.EG.warningText)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .egPixelBackground(.community)
        .disabled(model.isPosting)
        .task {
            async let trips: Void = model.loadTripsIfNeeded()
            async let archives: Void = model.loadArchivesIfNeeded()
            _ = await (trips, archives)
        }
        .onChange(of: model.regions) { _, regions in
            if regions.count > PostComposeModel.maxRegions {
                model.regions = Array(regions.prefix(PostComposeModel.maxRegions))
                toast = EGToast("지역은 \(PostComposeModel.maxRegions)곳까지 고를 수 있어요")
            }
        }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast, bottomInset: 40)
        .egConfirm(isPresented: $askDiscard,
                   title: "쓰던 글을 버릴까요?",
                   message: "지금 나가면 고른 것과 쓴 글이 사라져요.",
                   confirmTitle: "버리기") {
            dismiss()
        }
        .egSheet(isPresented: $showCoursePicker, title: "공유할 코스") {
            SharePickList(phase: model.tripsPhase,
                          count: model.trips.count,
                          emptyText: "아직 만든 일정이 없어요.\n플래너에서 먼저 여행 일정을 만들어 주세요.",
                          retry: { Task { await model.loadTripsIfNeeded() } }) {
                ForEach(model.trips) { trip in
                    pickRow(title: trip.title,
                            detail: courseDetail(trip),
                            selected: model.course?.tripId == trip.tripId) {
                        model.pick(course: trip)
                        showCoursePicker = false
                    }
                }
            }
        }
        .egSheet(isPresented: $showArchivePicker, title: "공유할 아카이브") {
            SharePickList(phase: model.archivesPhase,
                          count: model.archives.count,
                          emptyText: "내가 만든 아카이브가 없어요.\n함께 만드는 남의 아카이브는 공유할 수 없어요.",
                          retry: { Task { await model.loadArchivesIfNeeded() } }) {
                ForEach(model.archives) { item in
                    pickRow(title: item.title,
                            detail: archiveDetail(item),
                            selected: model.archive?.archiveId == item.archiveId) {
                        model.pick(archive: item)
                        showArchivePicker = false
                    }
                }
            }
        }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                if model.hasChanges { askDiscard = true } else { dismiss() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("닫기")

            Text("게시물 쓰기")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()

            Button {
                Task { await submit() }
            } label: {
                if model.isPosting {
                    HStack(spacing: 6) {
                        ProgressView().tint(Color.EG.onButtonDisabled)
                        if let progress = uploadProgress { Text(progress).monospacedDigit() }
                    }
                } else {
                    Text("올리기")
                }
            }
            .buttonStyle(.eg(.primary, size: .small))
            .disabled(!model.canPost)
            .accessibilityHint(model.missing ?? "")
        }
        .padding(.leading, 12)
        .padding(.trailing, 20)
        .padding(.vertical, 8)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.egBody(13, .bold))
            .foregroundStyle(Color.EG.textBody)
    }

    // MARK: - 고른 코스 · 아카이브

    @ViewBuilder
    private var courseSlot: some View {
        if let course = model.course {
            filledSlot(thumb: SlotThumb(url: course.thumbnailUrl, symbol: "map",
                                        tint: Color(hex: "#EAF3E0"), line: Color(hex: "#CFE6C6")),
                       title: course.title,
                       detail: "코스 · \(courseDetail(course)) · 지역은 코스에서 자동으로",
                       kindName: "코스",
                       onChange: { showCoursePicker = true },
                       onRemove: { model.course = nil })
        } else {
            Button {
                showCoursePicker = true
            } label: {
                emptySlot("공유할 코스 고르기", symbol: "map")
            }
            .buttonStyle(.plain)
            .accessibilityHint("내 일정에서 골라요")
        }
    }

    @ViewBuilder
    private var archiveSlot: some View {
        if let archive = model.archive {
            filledSlot(thumb: SlotThumb(url: archive.coverImageUrl, symbol: "photo.on.rectangle.angled",
                                        tint: Color(hex: "#8E3B3B"), line: Color.EG.outline, symbolColor: .white),
                       title: archive.title,
                       detail: "아카이브 · \(archiveDetail(archive))",
                       kindName: "아카이브",
                       onChange: { showArchivePicker = true },
                       onRemove: { model.archive = nil })
        } else {
            Button {
                showArchivePicker = true
            } label: {
                emptySlot("공유할 아카이브 고르기", symbol: "photo.on.rectangle.angled")
            }
            .buttonStyle(.plain)
            .accessibilityHint("내가 만든 아카이브에서 골라요")
        }
    }

    /// 고른 카드: 누르면 다른 걸로 바꾸고, 오른쪽 ✕로 빼요
    private func filledSlot(thumb: SlotThumb, title: String, detail: String, kindName: String,
                            onChange: @escaping () -> Void, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Button(action: onChange) {
                HStack(spacing: 12) {
                    thumb
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                            .font(.egBody(14, .bold))
                            .foregroundStyle(Color.EG.textBody)
                            .lineLimit(1)
                        Text(detail)
                            .font(.egBody(12))
                            .foregroundStyle(Color.EG.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Text("바꾸기")
                        .font(.egBody(13, .bold))
                        .foregroundStyle(Color.EG.green)
                }
                .padding(.leading, 12)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("다른 \(kindName)로 바꿔요")

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundStyle(Color.EG.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.EG.outline.opacity(0.12)))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(kindName) 빼기")
        }
        .padding(.trailing, 2)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }

    private func emptySlot(_ title: String, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 15, weight: .bold))
            Text(title)
                .font(.egBody(14, .bold))
            Spacer(minLength: 0)
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.EG.textSecondary)
        }
        .foregroundStyle(Color.EG.textBody)
        .padding(.horizontal, 14)
        .frame(minHeight: 64)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.EG.lineDashed, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
        .contentShape(Rectangle())
    }

    private func courseDetail(_ trip: TripSummary) -> String {
        "\(TripFormatting.length(trip.startDate, trip.endDate)) · \(trip.placeCount)곳"
    }

    private func archiveDetail(_ item: ArchiveSummary) -> String {
        "\(item.theme.name) · 사진·영상 \(item.itemCount)"
    }

    // MARK: - 지역 (코스 없이 올릴 때)

    private var regionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(Text("여행 지역 ").font(.egBody(13, .bold)))\(Text("· 코스 없이 올리면 꼭 골라주세요").font(.egBody(13)).foregroundColor(Color(hex: "#A0521A")))")
                .foregroundStyle(Color.EG.textBody)
                .padding(.top, 4)
            RegionPicker(selection: $model.regions)
        }
    }

    // MARK: - 한마디

    private var editor: some View {
        VStack(alignment: .trailing, spacing: 4) {
            TextField("한마디", text: $model.content,
                      prompt: Text("어떤 여행이었는지 들려주세요").foregroundStyle(Color.EG.textPlaceholder),
                      axis: .vertical)
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textTitle)
                .lineSpacing(5)
                .lineLimit(5...)
                .focused($contentFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceInput))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(model.isContentOver ? Color.EG.errorLine
                                  : (contentFocused ? Color.EG.outline : Color.EG.lineMuted), lineWidth: 2))
                .accessibilityLabel("한마디")
            Text("\(model.content.count)/\(PostComposeModel.maxContentLength)")
                .font(.egCaption)
                .monospacedDigit()
                .foregroundStyle(model.isContentOver ? Color.EG.errorText : Color.EG.textSecondary)
        }
    }

    // MARK: - 사진

    /// 올리는 중이면 "40%" (사진이 있을 때만)
    private var uploadProgress: String? {
        switch model.upload.phase {
        case .preparing, .uploading: "\(Int((model.upload.progress * 100).rounded()))%"
        default: nil
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                label("사진")
                Text("\(model.photos.count) / \(PostComposeModel.photoLimit) · 고르지 않아도 돼요")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .monospacedDigit()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.photos, id: \.self) { item in
                        photoTile(item)
                    }
                    if model.photos.count < PostComposeModel.photoLimit {
                        PhotosPicker(selection: $model.photos, maxSelectionCount: PostComposeModel.photoLimit,
                                     selectionBehavior: .ordered, matching: .images,
                                     preferredItemEncoding: .current) {
                            VStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 22, weight: .semibold))
                                Text("사진 추가")
                                    .font(.egBody(11, .bold))
                            }
                            .foregroundStyle(Color.EG.textSecondary)
                            .frame(width: 76, height: 76)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color(hex: "#A88E76"), style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(model.isPosting)
                        .accessibilityLabel("사진 추가")
                    }
                }
                .padding(.vertical, 6)
                .padding(.trailing, 6)
            }
            .padding(.vertical, -6)
        }
        .padding(.top, 4)
    }

    private func photoTile(_ item: PhotosPickerItem) -> some View {
        Group {
            if let image = model.previews[item] {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.EG.surfaceMuted.overlay { ProgressView() }
            }
        }
        .frame(width: 76, height: 76)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .overlay(alignment: .topLeading) {
            if model.photos.first == item {
                Text("대표")
                    .font(.egBody(10, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color(hex: "#FAD889")))
                    .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 1.5))
                    .padding(5)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button { model.removePhoto(item) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.EG.outline))
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(model.isPosting)
            .offset(x: 10, y: -10)
            .accessibilityLabel("사진 빼기")
        }
        .accessibilityElement(children: .contain)
    }

    /// 디자인 아래 안내 — 고른 종류에 따라 문장이 바뀌어요
    private var note: some View {
        Text([model.kind.includesCourse ? "코스는 다른 사람이 시작일만 정해서 자기 일정으로 가져갈 수 있어요." : nil,
              model.kind.includesArchive ? "아카이브는 틀(테마·배치)만 가져갈 수 있고 사진은 복사되지 않아요." : nil]
            .compactMap { $0 }.joined(separator: " "))
            .font(.egBody(12))
            .foregroundStyle(Color.EG.textSecondary)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceSunken))
    }

    // MARK: - 고르기 시트 한 줄

    private func pickRow(title: String, detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.egBody(15, .medium))
                        .foregroundStyle(Color.EG.textBody)
                        .lineLimit(1)
                    Text(detail)
                        .font(.egCaptionSmall)
                        .foregroundStyle(Color.EG.textSecondary)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.EG.green)
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - 올리기

    private func submit() async {
        contentFocused = false
        guard let posted = await model.post() else { return }
        dismiss()
        onPosted(posted)
    }
}

// MARK: - 코스 · 아카이브 · 둘 다

private struct KindTabs: View {
    @Binding var selection: PostComposeModel.Kind

    var body: some View {
        HStack(spacing: 0) {
            ForEach(PostComposeModel.Kind.allCases) { kind in
                let selected = kind == selection
                Button {
                    selection = kind
                } label: {
                    Text(kind.rawValue)
                        .font(.egDisplay(15))
                        .foregroundStyle(Color.EG.textTitle)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Capsule().fill(selected ? Color.EG.surface : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surfaceMuted))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .animation(.snappy(duration: 0.2), value: selection)
    }
}

/// 44 정사각 썸네일. 사진이 없으면 그림 기호
private struct SlotThumb: View {
    let url: URL?
    let symbol: String
    let tint: Color
    let line: Color
    var symbolColor: Color = Color.EG.green

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(tint)
            .overlay {
                if let url {
                    RemotePhoto(url: url)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(symbolColor)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(line, lineWidth: 2))
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
    }
}

/// 고르기 시트 — 불러오는 중 · 실패 · 비었음 · 목록
private struct SharePickList<Rows: View>: View {
    let phase: PostComposeModel.ListPhase
    let count: Int
    let emptyText: String
    let retry: () -> Void
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        Group {
            switch phase {
            case .idle, .loading:
                ProgressView()
                    .tint(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: 10) {
                    Text("목록을 불러오지 못했어요.")
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.textSecondary)
                    Button("다시 시도", action: retry)
                        .buttonStyle(.eg(.secondary, size: .small))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                if count == 0 {
                    Text(emptyText)
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            rows()
                        }
                    }
                    .egCard(.standard, padding: 0, radius: 16)
                }
            }
        }
        // 몇 개 없으면 그만큼만 (한 줄 56), 많으면 340에서 스크롤
        .frame(height: phase == .loaded && count > 0 ? min(340, CGFloat(count) * 56 + 4) : 160)
    }
}
