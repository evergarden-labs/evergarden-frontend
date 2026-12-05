//
//  TimeCapsuleDetailView.swift
//  evergarden
//
//  타임캡슐 상세 (TC-03 · TC-05 · TC-06 · TC-07) — 디자인 캔버스 '타임캡슐 상세'
//  - 머리: 뒤로 · 상태 · '…'(삭제)
//  - 봉인 중 · 열 수 있음: 밤하늘 위 유리병(열 수 있으면 반짝여요) · 안내 문장
//    카드: 제목 · 묻은 날 · 열리는 조건(날짜 D-day / 장소 반경) · 기다린 막대 · '열면 볼 수 있어요'
//    · 열 수 있음 → '캡슐 열기' → 여는 연출 → 편지 · 사진
//    · 위치 캡슐 → '위치 확인하기' → 멀면 '○○에서 1.2km 떨어져 있어요'
//  - 열어봄: 편지(줄 공책) · 사진 · '답장 캡슐 묻기' · '열어본 기록 보기'
//  봉인 중에는 서버가 글 · 사진을 주지 않아서 '글 1편 · 사진 n장'은 보여 줄 수 없어요
//  역할별로 달라요 (CapsuleRole)
//  - 받은 캡슐: 보낸 사람을 보여 주고, 편지 서명도 그 사람 이름으로
//  - 보낸 캡슐: 열기 · 위치 확인이 없어요. 받는 사람이 열기 전엔 내용도 못 봐요 (서버가 안 줘요)
//  - 삭제는 내 목록에서만 — 상대 목록에는 남아요 (나에게 쓴 캡슐은 그냥 지워져요)
//
import SwiftUI

struct TimeCapsuleDetailView: View {
    /// 열거나 지워서 목록을 새로 받아야 할 때
    let onChange: () -> Void
    /// '열어본 기록 보기'
    let showOpenedList: () -> Void
    /// '보낸 캡슐 보기' (내가 보낸 캡슐을 받는 사람이 열었을 때)
    let showSentList: () -> Void
    /// '답장 캡슐 묻기' — 이 캡슐 제목과 받을 사람(주고받은 상대, 나에게 쓴 캡슐이면 nil)을 넘겨요
    let writeReply: (CapsuleReply) -> Void

    @State private var model: TimeCapsuleDetailModel
    @State private var askDelete = false
    @State private var toast: EGToast?
    @State private var viewerStart: Int64?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(AppSession.self) private var appSession

    init(capsuleId: Int64, onChange: @escaping () -> Void = {}, showOpenedList: @escaping () -> Void = {},
         showSentList: @escaping () -> Void = {}, writeReply: @escaping (CapsuleReply) -> Void = { _ in }) {
        _model = State(initialValue: TimeCapsuleDetailModel(capsuleId: capsuleId))
        self.onChange = onChange
        self.showOpenedList = showOpenedList
        self.showSentList = showSentList
        self.writeReply = writeReply
    }

    private static let sky = Color(hex: "#2E4F74")

    /// 이 캡슐에서 나는 누구인지 — 아직 못 받았으면 나에게 쓴 캡슐처럼
    private var role: CapsuleRole {
        model.detail?.role(myUserId: appSession.profile?.userId) ?? .toSelf
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                VStack(spacing: 0) {
                    header(nil)
                    EGLoadingView()
                        .frame(maxHeight: .infinity)
                }
                .background(Self.sky.ignoresSafeArea())
            case .failed:
                VStack(spacing: 0) {
                    header(nil)
                    if let error = model.error {
                        EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
                            .padding(20)
                            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.surface))
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
                            .padding(16)
                            .frame(maxHeight: .infinity)
                    }
                }
                .background(Self.sky.ignoresSafeArea())
            case .loaded:
                if let detail = model.detail {
                    if detail.status == .opened {
                        opened(detail)
                    } else {
                        closed(detail)
                    }
                }
            }
        }
        .overlay {
            if model.isOpening, let detail = model.detail {
                CapsuleOpeningView(span: CapsuleText.span(from: detail.createdAt, to: Date()))
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: model.isOpening)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 40)
        .onChange(of: model.notice) { _, notice in
            guard let notice else { return }
            toast = EGToast(notice)
            model.notice = nil
        }
        .egConfirm(isPresented: $askDelete,
                   title: deleteTitle,
                   message: deleteMessage,
                   confirmTitle: "삭제") {
            Task {
                if await model.delete() {
                    onChange()
                    dismiss()
                }
            }
        }
        .fullScreenCover(item: Binding(get: { viewerStart.map(ViewerStart.init) }, set: { viewerStart = $0?.id })) { start in
            ArchiveMediaViewer(media: model.detail?.media ?? [], startId: start.id)
        }
        .task { await model.load() }
    }

    private struct ViewerStart: Identifiable {
        let id: Int64
    }

    // MARK: - 머리

    private func header(_ detail: TimeCapsuleDetail?) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(hex: "#FFF6E4"))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color(hex: "#FFF6E4").opacity(0.16)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("타임캡슐 목록으로")
            Spacer()
            if let detail {
                let badge = detail.status.badge
                Text(badge.label)
                    .font(.egBody(12, .bold))
                    .foregroundStyle(Color(hex: badge.text))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color(hex: badge.fill)))
            }
            Spacer()
            Menu {
                Button(role == .toSelf ? "캡슐 삭제" : "내 목록에서 삭제", systemImage: "trash", role: .destructive) { askDelete = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color(hex: "#FFF6E4"))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color(hex: "#FFF6E4").opacity(0.16)))
            }
            .disabled(detail == nil || model.isDeleting)
            .opacity(detail == nil ? 0 : 1)
            .accessibilityLabel("캡슐 메뉴")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    // MARK: - 삭제 문구

    private var deleteTitle: String {
        switch role {
        case .toSelf: "캡슐을 삭제할까요?"
        case .received: "받은 캡슐을 삭제할까요?"
        case .sent: "보낸 캡슐을 삭제할까요?"
        }
    }

    private var deleteMessage: String {
        switch role {
        case .toSelf:
            model.detail?.status == .opened
                ? "담긴 편지가 사라지고\n되돌릴 수 없어요."
                : "열어보지 않은 편지도 함께 사라지고\n되돌릴 수 없어요."
        case .received:
            "내 목록에서만 사라지고 되돌릴 수 없어요.\n보낸 사람에게는 알리지 않아요."
        case .sent:
            "내 보낸 캡슐에서만 사라지고 되돌릴 수 없어요.\n받는 사람은 그대로 받아 볼 수 있어요."
        }
    }

    // MARK: - 봉인 중 · 열 수 있음

    private func closed(_ detail: TimeCapsuleDetail) -> some View {
        let ready = detail.status == .unlockable
        let tooFar: Bool = if case .tooFar = model.locationCheck { true } else { false }
        return ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 14) {
                    header(detail)
                    CapsuleJarBadge(image: detail.summary.jarImage, ready: ready)
                        .padding(.top, ready ? 24 : 10)
                        .padding(.bottom, ready ? 22 : 4)
                    Text(headline(detail, tooFar: tooFar))
                        .font(.egDisplay(28))
                        .foregroundStyle(Color(hex: "#FFF6E4"))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                        .accessibilityAddTraits(.isHeader)
                    Text(subline(detail, tooFar: tooFar))
                        .font(.egBody(14))
                        .foregroundStyle(Color(hex: "#DCE7F3"))
                        .lineSpacing(4)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, 36)
                .frame(maxWidth: .infinity)
                .background(alignment: .bottom) {
                    NightSky()
                        .padding(.top, -600)
                }

                conditionCard(detail)
                    .padding(.horizontal, 16)
                    .padding(.top, 26)
                    .padding(.bottom, 32)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color.EG.background.ignoresSafeArea())
        .refreshable { await model.load() }
    }

    private func headline(_ detail: TimeCapsuleDetail, tooFar: Bool) -> String {
        if detail.status == .unlockable {
            switch role {
            case .toSelf:
                return "\(CapsuleText.span(from: detail.createdAt, to: Date())) 전의 내가 보낸\n캡슐이 도착했어요"
            case .received:
                return "\(detail.sender?.nickname ?? "누군가")님이 보낸\n캡슐이 도착했어요"
            case .sent:
                return "\(detail.recipient?.nickname ?? "받는 사람")님에게\n캡슐이 도착했어요"
            }
        }
        return tooFar ? "조금만 더 가까이 가 주세요" : "아직 봉인되어 있어요"
    }

    private func subline(_ detail: TimeCapsuleDetail, tooFar: Bool) -> String {
        if role == .sent {
            let name = detail.recipient?.nickname ?? "받는 사람"
            if detail.status == .unlockable {
                return "\(name)님이 열면 알려 드려요. 그때부터 나도 글과 사진을 다시 볼 수 있어요."
            }
            return detail.unlockType == .location
                ? "\(name)님이 정해 둔 장소에 가면 열 수 있어요. 열기 전까지는 나도 글과 사진을 볼 수 없어요."
                : "정해 둔 날이 되면 \(name)님이 열 수 있어요. 열기 전까지는 나도 글과 사진을 볼 수 없어요."
        }
        switch (detail.status, detail.unlockType) {
        case (.unlockable, .date):
            return "약속한 날이 됐어요. 열면 그때 남긴 글과 사진을 볼 수 있어요."
        case (.unlockable, .location):
            return "약속한 장소에 왔어요. 열면 그때 남긴 글과 사진을 볼 수 있어요."
        case (_, .location) where tooFar:
            return "이 캡슐은 그 장소에서만 열려요."
        case (_, .location):
            return "정해 둔 장소에 가면 열 수 있어요. 그때까지 안에 든 글과 사진은 나도 볼 수 없어요."
        default:
            return "정해 둔 날이 되면 열 수 있어요. 그때까지 안에 든 글과 사진은 나도 볼 수 없어요."
        }
    }

    // MARK: - 조건 카드

    private func conditionCard(_ detail: TimeCapsuleDetail) -> some View {
        let summary = detail.summary
        let ready = detail.status == .unlockable
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(detail.title)
                    .font(.egDisplay(20))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Text("\(DateOnly(detail.createdAt).dotted)에 묻음")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .fixedSize()
            }

            if let person = personLine(detail) {
                Label {
                    Text(person)
                        .lineLimit(1)
                } icon: {
                    Image(systemName: role == .sent ? "paperplane" : "envelope.open")
                        .font(.system(size: 13, weight: .semibold))
                }
                .font(.egBody(14, .bold))
                .foregroundStyle(Color(hex: "#A0521A"))
            }

            conditionRow(detail)

            if detail.status == .sealed, detail.unlockType == .date, let fraction = summary.waitedFraction() {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Color(hex: "#EADCCB")
                        Color(hex: "#9FC6E8")
                            .frame(width: proxy.size.width * fraction)
                    }
                }
                .frame(height: 12)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.EG.outline, lineWidth: 2))
                .accessibilityElement()
                .accessibilityLabel("기다리는 기간 중 \(Int((fraction * 100).rounded()))% 지남")
            }

            Label {
                Text(role == .sent ? "편지와 사진 · 받는 사람이 열면 볼 수 있어요"
                     : ready ? "편지와 사진 · 열면 볼 수 있어요"
                     : detail.unlockType == .date ? "편지와 사진 · 열리는 날까지 비공개" : "편지와 사진 · 그 장소에 가기 전까지 비공개")
            } icon: {
                Image(systemName: "envelope")
                    .font(.system(size: 13, weight: .semibold))
            }
            .font(.egBody(13))
            .foregroundStyle(Color.EG.textSecondary)

            locationNotice(detail)

            if role == .sent {
                // 보낸 사람은 열 수 없어요 — 받는 사람만
                EmptyView()
            } else if ready {
                primaryButton(model.isOpening ? "여는 중…" : "캡슐 열기") {
                    Task {
                        if await model.open() { onChange() }
                    }
                }
                .disabled(model.isOpening)
            } else if detail.unlockType == .location {
                let checking = model.locationCheck == .checking
                primaryButton(checking ? "위치 확인 중…" : model.locationCheck == .idle ? "지금 위치 확인하기" : "위치 다시 확인하기") {
                    Task {
                        await model.checkLocation()
                        if model.detail?.status == .unlockable { onChange() }
                    }
                }
                .disabled(checking)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: "#FFFAF2")))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.EG.outline).offset(y: 4))
    }

    private func conditionRow(_ detail: TimeCapsuleDetail) -> some View {
        let condition = detail.unlockCondition
        let isDate = detail.unlockType == .date
        let value: String
        if isDate {
            value = (condition.unlockDate ?? detail.unlockDate)?.dotted ?? "정해 둔 날"
        } else {
            let place = condition.placeName ?? detail.placeName ?? "정해 둔 장소"
            value = condition.radiusMeters.map { "\(place) 반경 \(CapsuleText.meters(Double($0)))" } ?? place
        }
        let state = conditionState(detail)
        return HStack(spacing: 10) {
            Image(systemName: isDate ? "calendar" : "mappin.and.ellipse")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.EG.textBody)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text("열리는 조건 · \(isDate ? "날짜" : "위치")")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                Text(value)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textTitle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let state {
                Text(state.text)
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color(hex: state.color))
                    .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#F3EADD")))
        .accessibilityElement(children: .combine)
    }

    /// 조건 옆 짧은 상태 — "오늘 열림" · "D-1123" · "1.2km 떨어짐"
    private func conditionState(_ detail: TimeCapsuleDetail) -> (text: String, color: String)? {
        if detail.status == .unlockable {
            if role == .sent { return ("도착", "#A0521A") }
            if detail.unlockType == .location { return ("도착", "#A0521A") }
            let date = detail.unlockCondition.unlockDate ?? detail.unlockDate
            return (date == DateOnly.today ? "오늘 열림" : "열림", "#A0521A")
        }
        if detail.unlockType == .date {
            guard let days = detail.summary.daysLeft else { return nil }
            return (days == 0 ? "오늘 열림" : "D-\(days)", "#2E4F74")
        }
        if case .tooFar(let meters) = model.locationCheck {
            return ("\(CapsuleText.meters(meters)) 떨어짐", "#B3261E")
        }
        return nil
    }

    @ViewBuilder
    private func locationNotice(_ detail: TimeCapsuleDetail) -> some View {
        switch model.locationCheck {
        case .tooFar(let meters):
            let place = detail.unlockCondition.placeName ?? detail.placeName ?? "정해 둔 장소"
            let radius = detail.unlockCondition.radiusMeters.map { "\(CapsuleText.meters(Double($0))) 안으로 가면 열 수 있어요." } ?? ""
            notice(bold: "지금은 열 수 없어요.",
                   text: "\(place)에서 \(CapsuleText.meters(meters)) 떨어져 있어요. \(radius)")
        case .denied:
            VStack(alignment: .leading, spacing: 6) {
                notice(bold: "위치 권한이 꺼져 있어요.",
                       text: "설정에서 EverGarden의 위치 접근을 '앱을 사용하는 동안'으로 바꿔 주세요.")
                Button("설정 열기") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.egBody(13, .bold))
                .foregroundStyle(Color(hex: "#2F6E55"))
                .padding(.leading, 4)
            }
        case .unavailable:
            notice(bold: "위치를 못 찾았어요.", text: "밖으로 나가 잠시 뒤 다시 확인해 주세요.")
        case .idle, .checking:
            EmptyView()
        }
    }

    private func notice(bold: String, text: String) -> some View {
        Text("\(Text(bold).font(.egBody(13, .bold))) \(text)")
            .font(.egBody(13))
            .foregroundStyle(Color(hex: "#8C1D18"))
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#FBE1DD")))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: "#C2554B"), lineWidth: 2))
            .accessibilityAddTraits(.isStaticText)
    }

    private func primaryButton(_ title: String, fill: String = "#F9D58C", action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.egDisplay(20))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(Color(hex: fill)))
                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 4)
    }

    // MARK: - 열어봄

    private func opened(_ detail: TimeCapsuleDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(detail)
                    .padding(.horizontal, -16)
                VStack(alignment: .leading, spacing: 4) {
                    Text(detail.title)
                        .font(.egDisplay(28))
                        .foregroundStyle(Color(hex: "#FFF6E4"))
                        .accessibilityAddTraits(.isHeader)
                    Text(openedLine(detail))
                        .font(.egBody(13))
                        .foregroundStyle(Color(hex: "#DCE7F3"))
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 10)

                CapsuleLetter(content: detail.content ?? "",
                              signature: CapsuleText.signature(detail.createdAt,
                                                               from: role == .received ? detail.sender?.nickname : nil))

                if !detail.media.isEmpty {
                    CapsulePhotoGrid(media: detail.media) { viewerStart = $0.mediaId }
                }

                HStack(spacing: 10) {
                    openedButton("답장 캡슐 묻기", fill: "#FFFAF2") { writeReply(reply(to: detail)) }
                    if role == .sent {
                        openedButton("보낸 캡슐 보기", fill: "#F4A9A3") {
                            showSentList()
                            dismiss()
                        }
                    } else {
                        openedButton("열어본 기록 보기", fill: "#F4A9A3") {
                            showOpenedList()
                            dismiss()
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background {
            NightSky()
                .ignoresSafeArea()
        }
    }

    private func openedButton(_ title: String, fill: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.egDisplay(16))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(Capsule().fill(Color(hex: fill)))
                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// 받은 캡슐이면 보낸 사람에게, 보낸 캡슐이면 받은 사람에게, 나에게 쓴 캡슐이면 나에게
    private func reply(to detail: TimeCapsuleDetail) -> CapsuleReply {
        let to: PostAuthor? = switch detail.role(myUserId: appSession.profile?.userId) {
        case .received: detail.sender
        case .sent: detail.recipient
        case .toSelf: nil
        }
        return CapsuleReply(title: detail.title, to: to)
    }

    /// "2025.11.29에 묻고 · 2026.11.29에 열었어요 · 1년 만"
    /// 받은 캡슐 "바다정원사님이 2025.11.29에 보내고 · …", 보낸 캡슐 "2025.11.29에 보내고 · 2026.11.29에 바다정원사님이 열었어요 · …"
    private func openedLine(_ detail: TimeCapsuleDetail) -> String {
        let buried = DateOnly(detail.createdAt).dotted
        let start: String = switch role {
        case .toSelf: "\(buried)에 묻"
        case .received: "\(detail.sender?.nickname ?? "누군가")님이 \(buried)에 보내"
        case .sent: "\(buried)에 보내"
        }
        guard let openedAt = detail.openedAt else { return role == .toSelf ? "\(buried)에 묻었어요" : "\(start)고 아직 열지 않았어요" }
        let opener = role == .sent ? "\(detail.recipient?.nickname ?? "받는 사람")님이 " : ""
        return "\(start)고 · \(DateOnly(openedAt).dotted)에 \(opener)열었어요 · \(CapsuleText.span(from: detail.createdAt, to: openedAt)) 만"
    }

    /// 조건 카드의 사람 줄 — "바다정원사님이 보냈어요" · "바다정원사님에게 보냈어요" · 나에게 쓴 캡슐은 없음
    private func personLine(_ detail: TimeCapsuleDetail) -> String? {
        switch role {
        case .toSelf: nil
        case .received: detail.sender.map { "\($0.nickname)님이 보냈어요" }
        case .sent: detail.recipient.map { "\($0.nickname)님에게 보냈어요" }
        }
    }
}

// MARK: - 밤하늘

private struct NightSky: View {
    var body: some View {
        Color(hex: "#2E4F74")
            .overlay(alignment: .bottomLeading) {
                // 별은 아래쪽(보이는 곳)에서부터 찍어요
                GeometryReader { proxy in
                    ForEach(Self.stars.indices, id: \.self) { index in
                        let star = Self.stars[index]
                        Rectangle()
                            .fill(Color(hex: star.gold ? "#FFD36E" : "#FFE7A8"))
                            .frame(width: star.size, height: star.size)
                            .position(x: proxy.size.width * star.x, y: proxy.size.height - star.fromBottom)
                    }
                }
            }
            .accessibilityHidden(true)
    }

    private static let stars: [(x: CGFloat, fromBottom: CGFloat, size: CGFloat, gold: Bool)] = [
        (0.12, 320, 4, false), (0.24, 364, 6, false), (0.77, 336, 4, false),
        (0.85, 270, 6, true), (0.15, 210, 4, true), (0.72, 180, 4, false),
    ]
}

// MARK: - 유리병

private struct CapsuleJarBadge: View {
    let image: String
    let ready: Bool
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(image)
            .resizable()
            .interpolation(.none)
            .scaledToFill()
            .frame(width: 112, height: 112)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .saturation(ready ? 1 : 0.4)
            .brightness(ready ? 0 : -0.1)
            .frame(width: 150, height: 150)
            .background(RoundedRectangle(cornerRadius: 36, style: .continuous).fill(Color(hex: ready ? "#F9D58C" : "#5C7EA3")))
            .overlay(RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(Color(hex: "#FFF1DC"), lineWidth: 3))
            .background {
                if ready {
                    ZStack {
                        RoundedRectangle(cornerRadius: 60, style: .continuous)
                            .fill(Color(hex: "#FFD36E").opacity(0.08))
                            .padding(glow ? -32 : -22)
                        RoundedRectangle(cornerRadius: 48, style: .continuous)
                            .fill(Color(hex: "#FFD36E").opacity(glow ? 0.28 : 0.18))
                            .padding(glow ? -16 : -10)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: ready ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color(hex: ready ? "#3B2A1E" : "#2E4F74"))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color(hex: ready ? "#F9D58C" : "#DDE6F0")))
                    .overlay(Circle().strokeBorder(Color(hex: "#2E4F74"), lineWidth: 3))
                    .offset(x: 10, y: 10)
            }
            .accessibilityElement()
            .accessibilityLabel(ready ? "열 수 있는 유리병" : "봉인된 유리병")
            .onAppear {
                guard ready, !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { glow = true }
            }
    }
}

// MARK: - 편지

private struct CapsuleLetter: View {
    let content: String
    let signature: String

    /// 줄 공책 한 줄 높이 — 글줄과 맞춰요
    private static let lineHeight: CGFloat = 30
    private static let fontSize: CGFloat = 17
    private static var spacing: CGFloat {
        let natural = UIFont(name: "Jua-Regular", size: fontSize)?.lineHeight ?? 22
        return max(lineHeight - natural, 0)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 10) {
            Text(content)
                .font(.custom("Jua-Regular", fixedSize: Self.fontSize))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .lineSpacing(Self.spacing)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Text("— \(signature)")
                .font(.egDisplay(15))
                .foregroundStyle(Color.EG.textSecondary)
        }
        .padding(EdgeInsets(top: 26, leading: 20, bottom: 20, trailing: 20))
        .background {
            Color(hex: "#FFFDF6")
                .overlay(alignment: .top) {
                    // 글줄 아래마다 연한 줄
                    Canvas { context, size in
                        var y: CGFloat = 26 + Self.lineHeight - Self.spacing / 2
                        while y < size.height - 20 {
                            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)),
                                         with: .color(Color(hex: "#EEE3CF")))
                            y += Self.lineHeight
                        }
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: "#D7C6AF"), lineWidth: 2))
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: "#2E1D12").opacity(0.25)).offset(y: 5))
        .overlay(alignment: .top) {
            // 봉랍
            Ellipse()
                .fill(Color(hex: "#C2554B"))
                .overlay(Ellipse().strokeBorder(Color(hex: "#8E3B3B"), lineWidth: 2))
                .frame(width: 44, height: 24)
                .offset(y: -12)
                .accessibilityHidden(true)
        }
        .padding(.top, 12)
    }
}

// MARK: - 사진

private struct CapsulePhotoGrid: View {
    let media: [Media]
    let select: (Media) -> Void

    var body: some View {
        switch media.count {
        case 1:
            tile(media[0]).frame(height: 228)
        case 2:
            HStack(spacing: 8) {
                tile(media[0])
                tile(media[1])
            }
            .frame(height: 180)
        default:
            // 큰 칸 하나 + 작은 칸 둘 (1.3 : 1). 더 있으면 마지막 칸에 '+n'
            GeometryReader { proxy in
                let big = (proxy.size.width - 8) * 1.3 / 2.3
                HStack(spacing: 8) {
                    tile(media[0])
                        .frame(width: big)
                    VStack(spacing: 8) {
                        tile(media[1])
                        tile(media[2], more: media.count - 3)
                    }
                }
            }
            .frame(height: 228)
        }
    }

    private func tile(_ item: Media, more: Int = 0) -> some View {
        Button { select(item) } label: {
            ArchiveMediaThumb(media: item)
                .overlay {
                    if more > 0 {
                        Color.black.opacity(0.45)
                        Text("+\(more)")
                            .font(.egDisplay(24))
                            .foregroundStyle(.white)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: "#FFF1DC"), lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(more > 0 ? "사진 크게 보기, \(more)장 더" : item.type == .video ? "영상 보기" : "사진 크게 보기")
    }
}
