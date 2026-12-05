//
//  GardenView.swift
//  evergarden
//
//  정원 탭 (GARDEN-01) — 디자인 캔버스 '정원 (자동 배치)' · '빈 정원 (첫 방문)'
//  - 화단 배경 위 정해진 16자리에, 해금한 순서대로 1번 자리부터 식물을 심어요(ADR-066)
//  - 위: '○○의 정원' · 식물 수 · 알림 종
//  - 식물을 누르면 위에 정보 카드(이름 · 지역 전용 · 성장 단계 · 해금일 · 자리 번호), 다시 누르면 닫혀요
//  - 아직 식물이 없으면 '아직 정원이 비어 있어요' 카드 → '첫 지역 인증하기'
//  - '여행 지도' 칩 · '지역 인증하고 키우기' 버튼 → 여행 지도(지역 인증). 돌아오면 정원을 다시 받아요
//  - '도감' 칩 → 정원 도감, 정보 카드 '자세히 보기' → 식물 상세. 상세의 '정원에서 보기'는 정원으로 돌아와 그 식물을 골라 둬요
//
//  자리 좌표는 디자인 캔버스(390×844) 기준이고, 배경을 화면에 채운 비율대로 옮겨요
//
import SwiftUI

struct GardenView: View {
    @State private var model = GardenModel()
    @Environment(AppSession.self) private var appSession
    @Environment(UnreadNotifications.self) private var unread
    @Environment(\.selectTab) private var selectTab
    @State private var path: [GardenRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .top) {
                GardenBed(objects: model.objects, selectedId: model.selectedId) { model.toggle($0) }

                VStack(alignment: .leading, spacing: 12) {
                    header
                    if model.phase == .loaded { chips }
                    if let selected = model.selected {
                        infoCard(selected)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .animation(.easeOut(duration: 0.2), value: model.selectedId)

                content
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: GardenRoute.self) { route in
                switch route {
                case .map:
                    TravelMapView(showCollection: { path = [.collection] })
                case .collection:
                    GardenCollectionView()
                case .detail(let object):
                    GardenObjectDetailView(object: object) {
                        model.selectedId = object.id
                        path = []
                    }
                }
            }
            .onChange(of: path.isEmpty) { _, isEmpty in
                // 인증으로 식물이 생기거나 자랐을 수 있어요
                if isEmpty { Task { await model.load() } }
            }
        }
        .task { await model.load() }
    }

    // MARK: - 상태별

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } })
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
                    .padding(.horizontal, 16)
                    .frame(maxHeight: .infinity)
            }
        case .loaded:
            Group {
                if model.isEmpty {
                    emptyCard
                } else {
                    growButton
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.horizontal, 16)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.bottom, Self.bottomInset)
        }
    }

    /// 하단 탭 바 위로 띄우는 거리 (디자인: 화면 아래에서 116)
    private static let bottomInset: CGFloat = 96

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("\(appSession.profile?.nickname ?? "나")의 정원")
                    .font(.egDisplay(18))
                    .foregroundStyle(Color.EG.textBody)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if model.phase == .loaded {
                    Text("식물 \(model.objects.count)")
                        .font(.egBody(13, .bold))
                        .foregroundStyle(Color.EG.greenText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.EG.greenTint))
                        .accessibilityLabel("식물 \(model.objects.count)개")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface.opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))

            bell
        }
    }

    private var bell: some View {
        NavigationLink {
            NotificationListView()
        } label: {
            Image(systemName: "bell")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.EG.textBody)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.EG.surface))
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Circle().fill(Color.EG.outline).offset(y: 3))
                .overlay(alignment: .topTrailing) {
                    if let badge = unread.badgeText {
                        EGCountBadge(text: badge)
                            .offset(x: 4, y: -4)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("알림")
        .accessibilityValue(unread.badgeText.map { "안 읽은 알림 \($0)개" } ?? "")
    }

    // MARK: - 고른 식물

    private func infoCard(_ object: UserGardenObject) -> some View {
        let plant = object.gardenObject
        let growth = object.isFullyGrown ? "다 자랐어요" : "성장 \(object.stage) / \(plant.maxStage)단계"
        let slot = model.slotNumber(of: object).map { " \($0)번 자리에" } ?? ""
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(plant.name)
                    .font(.egDisplay(20))
                    .foregroundStyle(Color.EG.textBody)
                Spacer(minLength: 4)
                if let region = plant.region {
                    Text("\(RegionCatalog.shortName(region.name)) 전용")
                        .font(.egBody(12, .bold))
                        .foregroundStyle(Color.EG.textTitle)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(hex: "#F6C9C4")))
                }
            }
            Text("\(growth) · \(Self.dayText(object.unlockedAt))에 해금해서\(slot) 자동으로 심겼어요")
                .font(.egBody(13))
                .foregroundStyle(Color(hex: "#5E4636"))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            NavigationLink(value: GardenRoute.detail(object)) {
                HStack(spacing: 2) {
                    Text("자세히 보기")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                }
                .font(.egBody(13, .bold))
                .foregroundStyle(Color(hex: "#2F6E55"))
                .padding(.vertical, 2)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(plant.name) 자세히 보기")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface)
                .shadow(color: Color(hex: "#281C14").opacity(0.18), radius: 10, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .accessibilityElement(children: .contain)
    }

    // MARK: - 여행 지도 · 도감으로

    private var chips: some View {
        HStack(spacing: 8) {
            chip("여행 지도", systemImage: "map") { path.append(.map) }
            chip("도감", systemImage: "book.closed") { path.append(.collection) }
        }
    }

    private func chip(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.egBody(14, .bold))
                .foregroundStyle(Color.EG.textBody)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(Capsule().fill(Color.EG.surface))
                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 3))
        }
        .buttonStyle(.plain)
    }

    private var growButton: some View {
        Button { path.append(.map) } label: {
            Label("지역 인증하고 키우기", systemImage: "scope")
                .font(.egDisplay(18))
                .foregroundStyle(Color.EG.textTitle)
                .padding(.horizontal, 20)
                .frame(height: 52)
                .background(Capsule().fill(Color.EG.buttonPrimary))
                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 4))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 빈 정원

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("아직 정원이 비어 있어요")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Text("여행지에서 지역 인증을 하면 그 지역의 첫 식물이 정원에 심어져요. 다시 방문하면 식물이 자라요.")
                .font(.egBody(14))
                .foregroundStyle(Color(hex: "#5E4636"))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            Button { path.append(.map) } label: {
                Text("첫 지역 인증하기")
                    .font(.egDisplay(19))
                    .foregroundStyle(Color.EG.textTitle)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Capsule().fill(Color.EG.buttonPrimary))
                    .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .background(Capsule().fill(Color.EG.outline).offset(y: 4))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            Button("먼저 여행 계획 세우기") { selectTab(.planner) }
                .font(.egBody(14, .bold))
                .foregroundStyle(Color(hex: "#2F6E55"))
                .padding(10)
                .frame(maxWidth: .infinity)
                .buttonStyle(.plain)
        }
        .padding(EdgeInsets(top: 20, leading: 18, bottom: 8, trailing: 18))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface)
                .shadow(color: Color(hex: "#281C14").opacity(0.18), radius: 10, y: 8)
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .overlay(alignment: .topTrailing) {
            Image("mascot_fairy")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 72)
                .offset(x: -14, y: -58)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
    }

    // MARK: - 날짜

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = TimeZone(identifier: "Asia/Seoul")
        formatter.dateFormat = "yyyy.MM.dd"
        return formatter
    }()

    static func dayText(_ date: Date) -> String { dayFormatter.string(from: date) }
}

// MARK: - 이동

/// 정원 탭 안에서 들어가는 화면
enum GardenRoute: Hashable {
    case map
    case collection
    case detail(UserGardenObject)
}

// MARK: - 화단

/// 배경 화단과 자동 배치된 식물. 디자인 캔버스(390×844) 좌표를 화면에 맞춰 옮겨요
private struct GardenBed: View {
    let objects: [UserGardenObject]
    let selectedId: Int64?
    let onPick: (UserGardenObject) -> Void

    private static let canvas = CGSize(width: 390, height: 844)
    /// 식물 그림 크기 (32px 픽셀아트를 3배)
    private static let plantSize: CGFloat = 96

    /// 자리 16개 — 식물 그림의 아래 가운데가 닿는 점. 1번부터 해금 순서대로 채워요(ADR-066)
    /// 디자인 캔버스 '정원 (자동 배치)'의 SLOTS 그대로
    private static let slots: [CGPoint] = [
        (160, 532), (230, 592), (250, 532), (140, 592), (70, 532), (320, 592), (230, 472), (160, 652),
        (340, 532), (50, 592), (140, 472), (250, 652), (320, 472), (70, 652), (50, 472), (340, 652),
    ].map { CGPoint(x: $0.0, y: $0.1) }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            // 배경을 화면에 채운 비율 (넘치는 쪽은 가운데 기준으로 잘림)
            let scale = max(size.width / Self.canvas.width, size.height / Self.canvas.height)
            let origin = CGPoint(x: (size.width - Self.canvas.width * scale) / 2,
                                 y: (size.height - Self.canvas.height * scale) / 2)
            ZStack(alignment: .topLeading) {
                Image("garden_bg")
                    .resizable()
                    .interpolation(.none)
                    .frame(width: Self.canvas.width * scale, height: Self.canvas.height * scale)
                    .offset(x: origin.x, y: origin.y)
                    .accessibilityLabel("여행하며 모은 식물들이 자라는 정원")

                // 아래 자리일수록 앞에 오도록 y 순서로 그려요
                ForEach(placed.sorted { $0.point.y < $1.point.y }, id: \.object.id) { item in
                    plant(item.object, number: item.number, selected: item.object.id == selectedId)
                        .frame(width: Self.plantSize * scale, height: Self.plantSize * scale)
                        .position(x: origin.x + item.point.x * scale,
                                  y: origin.y + (item.point.y - Self.plantSize / 2) * scale)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .background(Color(hex: "#5FA640"))
    }

    /// 자리를 넘는 식물(공통 오브젝트가 생기면)은 아직 그리지 않아요(ADR-066 — 그때 자리 규칙을 다시 정해요)
    private var placed: [(object: UserGardenObject, number: Int, point: CGPoint)] {
        zip(objects, Self.slots).enumerated().map { index, pair in (pair.0, index + 1, pair.1) }
    }

    private func plant(_ object: UserGardenObject, number: Int, selected: Bool) -> some View {
        Button { onPick(object) } label: {
            ZStack(alignment: .bottom) {
                Ellipse()
                    .strokeBorder(style: StrokeStyle(lineWidth: 3, dash: [6, 4]))
                    .foregroundStyle(Color(hex: "#FFF6E4"))
                    .frame(height: 26)
                    .padding(.horizontal, 10)
                    .offset(y: 6)
                    .opacity(selected ? 1 : 0)
                Image(GardenArt.imageName(for: object.gardenObject.name, stage: object.stage))
                    .resizable()
                    .interpolation(.none)
                    .scaledToFit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(number)번 자리, \(object.gardenObject.name), \(object.stage)단계")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
