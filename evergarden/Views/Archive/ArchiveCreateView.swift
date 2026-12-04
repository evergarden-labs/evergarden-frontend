//
//  ArchiveCreateView.swift
//  evergarden
//
//  새 아카이브 · ARCH-01 — 디자인 캔버스 '4 아카이브 › ArchiveCreate'
//  - 이름(1~60자) · 테마 4종 · 테마별 디자인(표지 · 틀 · 테이프) · 여행 일정 연결(선택)
//  - 디자인 키 접두사는 테마와 맞아야 해요(ADR-071). 테마를 바꾸면 그 테마의 디자인으로 바꿔 둠
//  - 일정 하나엔 아카이브 하나만(ADR-001) — 이미 연결된 일정은 고를 수 없게
//  - 기간은 입력받지 않아요. 사진 촬영일로 서버가 채움(ADR-030)
//
import SwiftUI

struct ArchiveCreateView: View {
    var onCreated: (ArchiveDetail) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var theme: ArchiveTheme = .album
    @State private var designKey = ArchiveTheme.album.defaultDesignKey
    /// 디자인 가로 줄에서 가운데 둘 타일 (테마를 바꾸면 고른 디자인으로 옮김)
    @State private var designScrollID: String?
    @State private var tripId: Int64?
    @State private var trips: [TripSummary] = []
    @State private var tripsFailed = false
    @State private var isSaving = false
    @State private var titleProblem: String?
    @State private var serverProblem: (title: String, message: String)?
    @State private var confirmClose = false

    private let client: APIClient = .shared

    init(onCreated: @escaping (ArchiveDetail) -> Void) {
        self.onCreated = onCreated
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                form
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .egPixelBackground(.archive)
        .egConfirm(isPresented: $confirmClose,
                   title: "만들던 아카이브를 닫을까요?",
                   message: "적은 내용은 저장되지 않아요.",
                   confirmTitle: "닫기") {
            dismiss()
        }
        .task { await loadTrips() }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                if trimmedTitle.isEmpty { dismiss() } else { confirmClose = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("닫기")
            .disabled(isSaving)

            Text("새 아카이브")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - 입력

    private var form: some View {
        VStack(alignment: .leading, spacing: 18) {
            EGTextField("이름", text: $title, placeholder: "예) 제주 겨울 귤밭",
                        message: titleProblem.map { .error($0) }, maxLength: 60)
                .onChange(of: title) { _, _ in titleProblem = nil }

            themePicker
            designPicker
            tripPicker

            if let serverProblem {
                EGBanner(.error, title: serverProblem.title, serverProblem.message)
            }

            Text("여행 기간은 따로 입력하지 않아요. 아카이브에 넣은 사진의 촬영일로 자동으로 채워져요.")
                .font(.egBody(12))
                .lineSpacing(3)
                .foregroundStyle(Color.EG.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#F3EADD")))
        }
    }

    private func sectionLabel(_ title: String, _ note: String) -> some View {
        Text("\(title) \(Text(note).font(.egCaptionSmall).foregroundStyle(Color.EG.textSecondary))")
            .font(.egLabel)
            .foregroundStyle(Color.EG.textBody)
    }

    // 테마

    private var themePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("테마", "· 나중에 바꿀 수 있어요")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(ArchiveTheme.allCases) { option in
                    ThemeCard(theme: option, selected: option == theme) {
                        endEditing()
                        guard option != theme else { return }
                        theme = option
                        designKey = option.designKey(keeping: designKey)
                        serverProblem = nil
                    }
                }
            }
        }
    }

    // 디자인

    private var designPicker: some View {
        let options = theme.designOptions
        return VStack(alignment: .leading, spacing: 8) {
            sectionLabel(theme.designTitle, "\(options.count)종 · 새 디자인이 계속 추가돼요")
            // scrollTo는 바깥 세로 스크롤까지 움직여서, 이 가로 줄만 움직이는 scrollPosition을 씀
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(options) { option in
                        ArchiveDesignTile(option: option, selected: option.key == designKey) {
                            endEditing()
                            designKey = option.key
                        }
                        .id(option.key)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }
            .scrollPosition(id: $designScrollID, anchor: .center)
            .padding(.horizontal, -20)
            .onChange(of: theme) { _, _ in designScrollID = designKey }
        }
    }

    // 일정

    private var selectedTrip: TripSummary? { trips.first { $0.tripId == tripId } }

    private var tripPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionLabel("여행 일정 연결", "· 선택")
            Menu {
                Button {
                    tripId = nil
                } label: {
                    if tripId == nil { Label("연결 안 함", systemImage: "checkmark") } else { Text("연결 안 함") }
                }
                ForEach(trips) { trip in
                    let linked = trip.linkedArchiveId != nil
                    Button {
                        tripId = trip.tripId
                        serverProblem = nil
                    } label: {
                        if trip.tripId == tripId {
                            Label(trip.title, systemImage: "checkmark")
                        } else {
                            Text(trip.title)
                        }
                        Text(linked ? "이미 연결됨" : Self.tripSubtitle(trip))
                    }
                    .disabled(linked)
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.EG.textSecondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(selectedTrip?.title ?? "연결 안 함")
                            .font(.egBody(15, .bold))
                            .foregroundStyle(Color.EG.textTitle)
                            .lineLimit(1)
                        if let selectedTrip {
                            Text(Self.tripSubtitle(selectedTrip))
                                .font(.egBody(12))
                                .foregroundStyle(Color.EG.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.EG.textBody)
                }
                .padding(.horizontal, 16)
                .frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
                .contentShape(Rectangle())
            }
            .accessibilityLabel("여행 일정 연결, \(selectedTrip?.title ?? "연결 안 함")")

            Text(tripsFailed ? "일정 목록을 불러오지 못했어요. 연결은 나중에 설정에서 할 수 있어요."
                             : "일정 하나에는 아카이브 하나만 연결돼요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
        }
    }

    /// "2027.01.10 – 01.12 · 제주특별자치도"
    static func tripSubtitle(_ trip: TripSummary) -> String {
        let period = TripFormatting.period(trip.startDate, trip.endDate)
        let regions = trip.regions.map(\.name).joined(separator: ", ")
        return regions.isEmpty ? period : "\(period) · \(regions)"
    }

    // MARK: - 아래 버튼

    private var footer: some View {
        VStack(spacing: 8) {
            if trimmedTitle.isEmpty {
                Text("이름을 적어 주세요")
                    .font(.egCaptionSmall)
                    .foregroundStyle(Color.EG.textSecondary)
            }
            Button {
                Task { await create() }
            } label: {
                if isSaving {
                    ProgressView().tint(Color.EG.textTitle)
                } else {
                    Text("\(theme.name) 아카이브 만들기")
                }
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(trimmedTitle.isEmpty || isSaving)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Color.EG.background.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Color.EG.lineSoft).frame(height: 2) }
    }

    // MARK: - 불러오기 · 만들기

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 연결할 일정 후보 — 최근 것부터 최대 100개면 충분
    private func loadTrips() async {
        do {
            var all: [TripSummary] = []
            for page in 1...2 {
                let result = try await client.page(.trips(page: page, size: PageSize.max))
                all += result.items
                if !result.meta.hasNext { break }
            }
            trips = all
        } catch let error as APIError {
            if error.kind != .cancelled { tripsFailed = true }
        } catch {}
    }

    private func create() async {
        isSaving = true
        defer { isSaving = false }
        let body = ArchiveCreateBody(title: trimmedTitle, theme: theme,
                                     designKey: theme.designKey(keeping: designKey), tripId: tripId)
        do {
            let detail = try await client.data(.createArchive(body))
            onCreated(detail)
            dismiss()
        } catch let error as APIError {
            switch error.code {
            case .tripArchiveAlreadyLinked:
                serverProblem = ("이 일정엔 이미 다른 아카이브가 있어요.", "다른 일정을 고르거나 연결하지 않고 만들어 주세요.")
                tripId = nil
                // 목록에 바로 '이미 연결됨'으로 보이게 다시 받음
                await loadTrips()
            case .tripNotFound:
                serverProblem = ("고른 일정을 찾을 수 없어요.", "지워진 일정이에요. 다른 일정을 골라 주세요.")
                tripId = nil
                await loadTrips()
            default:
                if let reason = error.fieldErrors["title"] {
                    titleProblem = reason
                } else if error.kind != .cancelled {
                    serverProblem = ("아카이브를 만들지 못했어요.", error.userMessage)
                }
            }
        } catch {}
    }
}

// MARK: - 테마 카드

private struct ThemeCard: View {
    let theme: ArchiveTheme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ThemeScene(theme: theme)
                    .frame(height: 86)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(theme.name)
                        .font(.egDisplay(18, relativeTo: .headline))
                        .foregroundStyle(Color.EG.textTitle)
                    Text(theme.summary)
                        .font(.egBody(12))
                        .foregroundStyle(Color.EG.textSecondary)
                        .lineLimit(2, reservesSpace: true)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: "#FFFAF2")))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Color.EG.outline : Color(hex: "#DCCBB8"), lineWidth: selected ? 3 : 2))
            .overlay(alignment: .topTrailing) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(Color(hex: "#22331C"))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.EG.green))
                        .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                        .padding(8)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.name), \(theme.summary)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// 테마 카드 위의 작은 장면 (디자인 캔버스 그대로)
private struct ThemeScene: View {
    let theme: ArchiveTheme

    var body: some View {
        GeometryReader { geo in
            let midX = geo.size.width / 2
            ZStack(alignment: .topLeading) {
                switch theme {
                case .book:
                    Color(hex: "#B98456").archiveTiled(ArchiveBackdrop.shelf.imageName)
                    HStack(alignment: .bottom, spacing: 2) {
                        PixelArt("spine_sea").frame(height: 72)
                        PixelArt("spine_maple").frame(height: 64)
                        PixelArt("spine_forest").frame(height: 76)
                        PixelArt("spine_night").frame(height: 68)
                            .rotationEffect(.degrees(8), anchor: .bottomLeading)
                    }
                    .frame(width: geo.size.width, height: geo.size.height - 6, alignment: .bottom)

                case .polaroid:
                    Color(hex: "#F5F1EA").archiveTiled(ArchiveBackdrop.wall.imageName)
                    sampleFrame("polaroid_white", sky: "#8FC4EC")
                        .rotationEffect(.degrees(-6))
                        .position(x: midX - 22, y: 44)
                    sampleFrame("polaroid_mint", sky: "#F6C9A8")
                        .rotationEffect(.degrees(5))
                        .position(x: midX + 26, y: 48)
                    PixelArt(ArchiveProp.clip.imageName).frame(height: 20).position(x: midX, y: 12)

                case .album:
                    Color(hex: "#B98456").archiveTiled(ArchiveBackdrop.shelf.imageName)
                    PixelArt("cover_forest").frame(height: 72)
                        .rotationEffect(.degrees(-4)).position(x: midX - 20, y: 44)
                    PixelArt("cover_tangerine").frame(height: 72)
                        .rotationEffect(.degrees(5)).position(x: midX + 22, y: 46)

                case .scrapbook:
                    Color(hex: "#CFA270").archiveTiled(ArchiveBackdrop.cork.imageName)
                    LinearGradient(stops: [.init(color: Color(hex: "#8FC4EC"), location: 0.55),
                                           .init(color: Color(hex: "#8CC47E"), location: 0.55)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: 56, height: 46)
                        .border(Color(hex: "#FFFDF8"), width: 3)
                        .rotationEffect(.degrees(-7))
                        .position(x: midX - 18, y: 42)
                    PixelArt("tape_pink").frame(width: 44)
                        .rotationEffect(.degrees(-12)).position(x: midX - 18, y: 18)
                    PixelArt("st_star").frame(height: 21).position(x: midX + 34, y: 30)
                    PixelArt("st_heart").frame(height: 18).position(x: midX + 30, y: 60)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// 하늘·풀 그림이 든 작은 폴라로이드
    private func sampleFrame(_ name: String, sky: String) -> some View {
        let height: CGFloat = 64
        let width = height * PolaroidFrame.aspectRatio
        let hole = PolaroidFrame.photoHole
        return ZStack(alignment: .topLeading) {
            LinearGradient(stops: [.init(color: Color(hex: sky), location: 0.5),
                                   .init(color: Color(hex: "#8CC47E"), location: 0.5)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: width * hole.width, height: height * hole.height)
                .offset(x: width * hole.minX, y: height * hole.minY)
            PixelArt(name).frame(width: width, height: height)
        }
        .frame(width: width, height: height)
    }
}

// MARK: - 디자인 칸

/// 설정 화면에서도 써요
struct ArchiveDesignTile: View {
    let option: ArchiveDesignOption
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                PixelArt(option.imageName)
                    .frame(height: option.previewHeight)
                    .frame(maxWidth: 64)
                    .frame(height: 78)
                Text(option.name)
                    .font(.egBody(12, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .frame(width: 76)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Color(hex: "#FFF1C9") : Color(hex: "#FFFAF2")))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? Color.EG.outline : Color(hex: "#E2D3C1"), lineWidth: selected ? 3 : 2))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.name)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview("새 아카이브") {
    let _ = EGFont.registerAll()
    ArchiveCreateView { _ in }
}

// MARK: - 키보드

private extension ArchiveCreateView {
    /// 테마 · 디자인을 고를 때 이름 칸 입력을 끝냄.
    /// 포커스가 남아 있으면 상태가 바뀔 때마다 SwiftUI가 이름 칸 쪽으로 스크롤을 끌어올려요
    func endEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
