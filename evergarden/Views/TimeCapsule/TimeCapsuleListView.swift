//
//  TimeCapsuleListView.swift
//  evergarden
//
//  타임캡슐 탭 (TC-02 · TC-06) — 디자인 캔버스 '타임캡슐 목록'
//  - 위: 밤하늘 · '타임캡슐' · 등불
//  - 열 수 있는 캡슐이 있으면 '지금 열 수 있는 캡슐이 n개 있어요' 띠
//  - '봉인된 캡슐 / 열어본 기록 / 보낸 캡슐' 탭
//  - 카드: 유리병 · 제목 · 열리는 조건(날짜 · D-day / 장소) · 상태(열 수 있음 · 봉인 중 · 열어봄) → 누르면 상세
//    다른 사람과 주고받은 캡슐은 "○○님이 보냄" · "○○님에게"를 한 줄 더 보여 줘요
//  - 오른쪽 아래 '+ 캡슐 묻기' → 만들기
//  - 타임캡슐 알림을 누르면 이 탭으로 와서 그 캡슐 상세가 바로 열려요 (CapsuleUnlockWatcher)
//
import SwiftUI

/// 타임캡슐 탭 안에서 갈 수 있는 화면
enum TimeCapsuleRoute: Hashable {
    case detail(Int64)
    /// 만들기 — 열어본 캡슐에서 답장으로 왔으면 그 캡슐 제목과 받을 사람
    case create(replyTo: CapsuleReply?)
}

struct TimeCapsuleListView: View {
    @State private var model = TimeCapsuleListModel()
    @State private var path: [TimeCapsuleRoute] = []
    /// 알림 · 토스트에서 열어 달라는 캡슐, 앱을 켤 때 새로 열린 위치 캡슐
    @Environment(CapsuleUnlockWatcher.self) private var watcher

    /// 밤하늘 최소 높이 (안전 영역 아래부터). 글자가 커지거나 띠가 생기면 그만큼 더 길어져요
    private static let skyMinHeight: CGFloat = 160
    /// 등불 원본 그림의 가로 픽셀 수 · 최대 너비 · 오른쪽 여백
    private static let lanternPixels: CGFloat = 78
    private static let lanternMax: CGFloat = 66
    private static let lanternTrailing: CGFloat = 28

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        NavigationStack(path: $path) {
            GeometryReader { proxy in
                let safeTop = proxy.safeAreaInsets.top
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        // 밤하늘 칸 — 제목 · 설명(· 띠) 높이만큼, 최소 skyMinHeight
                        VStack(alignment: .leading, spacing: 18) {
                            // 등불 자리(오른쪽 여백 20 바깥 부분 + 8 틈)만큼 글자 칸을 좁혀요
                            header
                                .padding(.trailing, Self.lanternMax + Self.lanternTrailing - 20 + 8)
                            if model.phase == .loaded, model.unlockableCount > 0 {
                                unlockableBanner
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                        .padding(.bottom, 22)
                        .frame(maxWidth: .infinity, minHeight: Self.skyMinHeight, alignment: .topLeading)
                        .background(alignment: .bottom) {
                            // 화면 맨 위(안전 영역 뒤)부터 이 칸 끝까지. 당겨 내릴 때 빈틈이 안 보이게 위로 넉넉히 더 그려요
                            sky(safeTop: safeTop)
                                .padding(.top, -(safeTop + Self.overscroll))
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            tabs
                                .padding(.bottom, 16)
                            content
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)
                    }
                    .padding(.bottom, 190)
                }
                .refreshable { await model.load() }
            }
            .overlay(alignment: .bottomTrailing) { createButton }
            .egPixelBackground(.capsule)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: TimeCapsuleRoute.self) { route in
                switch route {
                case .detail(let id):
                    TimeCapsuleDetailView(capsuleId: id,
                                          onChange: { Task { await model.load() } },
                                          showOpenedList: { model.tab = .opened },
                                          showSentList: { model.tab = .sent },
                                          writeReply: { reply in path.append(.create(replyTo: reply)) })
                    // 답장을 묻고 [상세 A, 만들기] → [상세 B]로 바뀌면 같은 자리라 화면이 A를 그대로 들고 있어요
                    .id(id)
                case .create(let replyTo):
                    TimeCapsuleCreateView(replyTo: replyTo) { created in
                        // 만든 캡슐로 — 뒤로 가면 목록 (다른 사람에게 보냈으면 보낸 캡슐 탭, 아니면 봉인된 캡슐 탭)
                        model.tab = created.recipient == nil ? .sealed : .sent
                        path = [.detail(created.capsuleId)]
                        Task { await model.load() }
                    }
                }
            }
        }
        .task { await model.load() }
        // 알림에서 왔으면 그 캡슐 상세로 (목록 위에 하나만)
        .onChange(of: watcher.pendingCapsuleId, initial: true) { _, id in
            guard let id else { return }
            path = [.detail(id)]
            watcher.pendingCapsuleId = nil
        }
        // 앱을 켤 때 위치 캡슐이 새로 열렸으면 목록도 다시
        .onChange(of: watcher.revision) { _, _ in
            Task { await model.load() }
        }
    }

    /// '+ 캡슐 묻기' — 탭 바 위 오른쪽에 떠 있어요
    private var createButton: some View {
        Button { path.append(.create(replyTo: nil)) } label: {
            Text("+ 캡슐 묻기")
                .font(.egDisplay(18))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .padding(.horizontal, 20)
                .frame(height: 52)
                .background(Capsule().fill(Color(hex: "#F4A9A3")))
                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 20)
        .padding(.bottom, 116)
        .accessibilityLabel("캡슐 묻기")
    }

    // MARK: - 밤하늘 · 머리

    private static let overscroll: CGFloat = 600

    /// 별 · 등불은 안전 영역 아래 기준 좌표 — 위로 더 그린 만큼(overscroll + safeTop) 내려서 찍어요
    private func sky(safeTop: CGFloat) -> some View {
        let top = Self.overscroll + safeTop
        return ZStack(alignment: .topLeading) {
            Color(hex: "#2E4F74")
            ForEach(Self.stars.indices, id: \.self) { index in
                let star = Self.stars[index]
                Rectangle()
                    .fill(Color(hex: star.gold ? "#FFD36E" : "#FFE7A8"))
                    .frame(width: star.size, height: star.size)
                    .offset(x: star.x, y: star.y + top)
            }
            Image("capsule_lantern")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: lanternWidth)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, Self.lanternTrailing)
                .offset(y: 14 + top)
        }
        .accessibilityHidden(true)
    }

    /// 등불 — 픽셀 그림이라 원본을 2배 · 3배처럼 딱 떨어지는 배율로만 키워요 (내림이라 lanternMax를 넘지 않아요).
    /// 3.5배처럼 어중간하면 어떤 픽셀은 3칸, 어떤 픽셀은 4칸이 되어 테두리가 깨져 보여요
    private var lanternWidth: CGFloat {
        let scale = max(1, floor(Self.lanternMax * displayScale / Self.lanternPixels))
        return Self.lanternPixels * scale / displayScale
    }

    /// 글자 · 등불과 겹치지 않는 자리 (제목 오른쪽, 설명 아래). y는 안전 영역 아래부터
    private static let stars: [(x: CGFloat, y: CGFloat, size: CGFloat, gold: Bool)] = [
        (172, 26, 4, false), (226, 46, 6, false), (262, 108, 4, true),
        (40, 144, 4, true), (190, 142, 4, false), (360, 148, 6, false),
    ]

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("타임캡슐")
                .font(.egDisplay(32))
                .foregroundStyle(Color(hex: "#FFF6E4"))
                .accessibilityAddTraits(.isHeader)
            Text("날짜가 되거나 그 장소에 가면\n미래의 나 · 소중한 사람에게 열려요")
                .font(.egBody(14))
                .foregroundStyle(Color(hex: "#DCE7F3"))
                .lineSpacing(4)
        }
    }

    /// 누르면 열 수 있는 캡슐로 — 하나면 그 캡슐, 여럿이면 목록 맨 위(봉인된 캡슐 탭)로
    private var unlockableBanner: some View {
        Button {
            if model.unlockableCount == 1, let capsule = model.firstUnlockable {
                path.append(.detail(capsule.capsuleId))
            } else {
                model.tab = .sealed
            }
        } label: {
            bannerLabel
        }
        .buttonStyle(.plain)
        .accessibilityHint(model.unlockableCount == 1 ? "캡슐 열러 가기" : "")
    }

    private var bannerLabel: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(hex: "#E9A93F"))
                .frame(width: 12, height: 12)
                .background(Circle().fill(Color(hex: "#E9A93F").opacity(0.3)).padding(-4))
            Text("지금 열 수 있는 캡슐이 \(model.unlockableCount)개 있어요")
                .font(.egBody(15, .bold))
                .foregroundStyle(Color.EG.textTitle)
            Spacer(minLength: 4)
            if model.unlockableCount == 1 {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: "#FFF1C9")))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.outline).offset(y: 4))
        .accessibilityElement(children: .combine)
    }

    // MARK: - 탭

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(TimeCapsuleListModel.Tab.allCases, id: \.self) { tab in
                let selected = model.tab == tab
                Button { model.tab = tab } label: {
                    Text(tab.title)
                        .font(.egDisplay(16))
                        .foregroundStyle(Color.EG.textTitle)
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .background(Capsule().fill(selected ? Color(hex: "#FFFAF2") : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color(hex: "#F1E8DB")))
        .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
        .animation(.easeOut(duration: 0.15), value: model.tab)
    }

    // MARK: - 목록

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } })
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
            }
        case .loaded:
            if model.items.isEmpty {
                empty
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(model.items) { capsule in
                        NavigationLink(value: TimeCapsuleRoute.detail(capsule.capsuleId)) {
                            CapsuleRow(capsule: capsule, isSent: model.tab == .sent)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 10) {
            // 나무 배경을 지운 새싹 병 (목록 카드의 썸네일은 배경 있는 그림 그대로)
            Image("capsule_jar_seed_clear")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(height: 96)
                .accessibilityHidden(true)
            Text(emptyTitle)
                .font(.egDisplay(20))
                .foregroundStyle(Color.EG.textTitle)
            Text(emptyMessage)
                .font(.egBody(14))
                .foregroundStyle(Color.EG.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }

    private var emptyTitle: String {
        switch model.tab {
        case .sealed: "아직 묻은 캡슐이 없어요"
        case .opened: "아직 열어본 캡슐이 없어요"
        case .sent: "아직 보낸 캡슐이 없어요"
        }
    }

    private var emptyMessage: String {
        switch model.tab {
        case .sealed: "날짜나 장소를 정해 두면, 그때 미래의 내가 열어 볼 수 있어요."
        case .opened: "봉인한 캡슐이 열리면 여기에 모여요."
        case .sent: "캡슐을 묻을 때 '다른 사람에게'를 고르면 소중한 사람에게 보낼 수 있어요. 받은 사람이 열면 알려 드려요."
        }
    }
}

// MARK: - 카드

private struct CapsuleRow: View {
    let capsule: TimeCapsuleSummary
    /// '보낸 캡슐' 탭의 카드 — 받는 사람을 보여 주고, 상태는 받는 사람 쪽 기준이에요
    var isSent = false

    var body: some View {
        let style = Style(capsule.status, isSent: isSent)
        HStack(spacing: 12) {
            jar
            VStack(alignment: .leading, spacing: 4) {
                Text(capsule.title)
                    .font(.egBody(16, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(1)
                Label {
                    Text(condition)
                        .lineLimit(1)
                } icon: {
                    Image(systemName: capsule.unlockType == .date ? "calendar" : "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .semibold))
                }
                .font(.egBody(13))
                .foregroundStyle(Color.EG.textSecondary)
                if let person {
                    Label {
                        Text(person)
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: isSent ? "paperplane" : "envelope.open")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .font(.egBody(12, .bold))
                    .foregroundStyle(Color(hex: "#A0521A"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(style.label)
                .font(.egBody(12, .bold))
                .foregroundStyle(Color(hex: style.text))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color(hex: style.fill)))
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: style.background)))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(capsule.status == .unlockable && !isSent ? Color.EG.outline : Color(hex: "#E2D3C1"), lineWidth: 2))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([capsule.title, person, condition, style.label].compactMap { $0 }.joined(separator: ", "))
    }

    /// "바다정원사님에게" (보낸 캡슐) · "바다정원사님이 보냄" (받은 캡슐) · 나에게 쓴 캡슐은 없음
    private var person: String? {
        if isSent { return capsule.recipient.map { "\($0.nickname)님에게" } }
        return capsule.sender.map { "\($0.nickname)님이 보냄" }
    }

    /// 열어본 캡슐은 첫 사진(둥근 틀), 없으면 배경 없는 유리병
    private var jar: some View {
        AsyncImage(url: capsule.thumbnailUrl) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
                    .frame(width: 58, height: 74)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                Image(capsule.jarClearImage).resizable().interpolation(.none).scaledToFit()
                    .frame(width: 58, height: 74)
            }
        }
        .frame(width: 58, height: 74)
    }

    /// "2030.01.01 · D-1130" / "2026.11.29 열림" / "해운대해수욕장 근처에서" / "2026.06.10 열어봄"
    private var condition: String {
        if capsule.status == .opened, let openedAt = capsule.openedAt {
            return "\(DateOnly(openedAt).dotted) 열어봄"
        }
        switch capsule.unlockType {
        case .date:
            guard let date = capsule.unlockDate else { return "날짜가 되면" }
            if capsule.status == .unlockable { return "\(date.dotted) 열림" }
            let days = capsule.daysLeft ?? 0
            return "\(date.dotted) · \(days == 0 ? "오늘 열림" : "D-\(days)")"
        case .location:
            return "\(capsule.placeName ?? "정해 둔 장소") 근처에서"
        }
    }

    private struct Style {
        var label: String
        let fill: String
        let text: String
        let background: String

        init(_ status: TimeCapsuleStatus, isSent: Bool) {
            (label, fill, text) = status.badge
            // 보낸 사람은 열 수 없어요 — '열 수 있음' 대신 상대에게 '도착'했다고만
            if isSent, status == .unlockable { label = "도착" }
            background = status == .unlockable && !isSent ? "#FFF6DC" : "#FFFAF2"
        }
    }
}
