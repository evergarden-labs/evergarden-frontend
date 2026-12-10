//
//  TimeCapsuleCreateView.swift
//  evergarden
//
//  타임캡슐 만들기 (TC-01) — 디자인 캔버스 '타임캡슐 만들기'
//  - 위: 뒤로 · '캡슐 묻기' · 씨앗 병
//  - 제목 · 누구에게(나에게 / 다른 사람에게 — 닉네임으로 찾기) · 담을 사진(n / 20) · 편지("미래의 나에게" · "○○에게")
//  - 언제 열릴까요? '날짜가 되면'(날짜 고르기) / '그 장소에 가면'(장소 고르기 · 반경 100m · 300m · 1km)
//  - 아래: '봉인하면 열릴 때까지 내용을 볼 수 없어요' · '봉인하고 묻기'
//  쓰던 게 있으면 나갈 때 한 번 물어봐요
//
import PhotosUI
import SwiftUI

struct TimeCapsuleCreateView: View {
    /// 다 만들었을 때 — 만든 캡슐로 넘어가요
    let onCreated: (TimeCapsuleDetail) -> Void

    @State private var model: TimeCapsuleCreateModel
    @State private var toast: EGToast?
    @State private var askLeave = false
    @State private var pickingPlace = false
    @State private var searchTask: Task<Void, Never>?
    @FocusState private var contentFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSession.self) private var appSession

    /// - replyTo: 열어본 캡슐에서 '답장 캡슐 묻기'로 왔으면 그 캡슐 제목과 받을 사람
    init(replyTo: CapsuleReply? = nil, onCreated: @escaping (TimeCapsuleDetail) -> Void) {
        let model = TimeCapsuleCreateModel()
        if let replyTo { model.prefill(reply: replyTo) }
        _model = State(initialValue: model)
        self.onCreated = onCreated
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    EGTextField("제목", text: $model.title, placeholder: "예) 해운대 노을",
                                message: model.titleError.map { .error($0) },
                                maxLength: TimeCapsuleCreateModel.titleLimit)
                        .onChange(of: model.title) { _, _ in model.clearServerError("title") }
                    recipientSection
                    photos
                    letter
                    condition
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .egPixelBackground(.capsule)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .egToast($toast, bottomInset: 140)
        .onChange(of: model.notice) { _, notice in
            guard let notice else { return }
            toast = EGToast(notice)
            model.notice = nil
        }
        .egConfirm(isPresented: $askLeave,
                   title: "쓰던 캡슐을 두고 나갈까요?",
                   message: "적은 글과 고른 사진이 사라져요.",
                   confirmTitle: "나가기") {
            dismiss()
        }
        .sheet(isPresented: $pickingPlace) {
            CapsulePlacePicker(initial: model.place, radius: model.radius) { model.place = $0 }
        }
        .interactiveDismissDisabled(model.isSubmitting)
        .onChange(of: appSession.profile?.userId, initial: true) { _, id in model.myUserId = id }
    }

    // MARK: - 머리

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                if model.isSubmitting { return }
                if model.hasDraft { askLeave = true } else { dismiss() }
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")
            Text("캡슐 묻기")
                .font(.egDisplay(24))
                .foregroundStyle(Color.EG.textTitle)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Image(CapsuleArt.seed)
                .resizable()
                .interpolation(.none)
                .scaledToFill()
                .frame(width: 40, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    // MARK: - 누구에게

    private var recipientSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("누구에게 보낼까요?")
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
            HStack(spacing: 8) {
                modeButton("나에게", selected: !model.sendsToOther) { model.sendsToOther = false }
                modeButton("다른 사람에게", selected: model.sendsToOther) { model.sendsToOther = true }
            }
            if model.sendsToOther {
                Group {
                    if let recipient = model.recipient {
                        chosenRecipient(recipient)
                    } else {
                        recipientSearch
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: "#FFFAF2")))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(model.recipientError == nil ? Color(hex: "#E2D3C1") : Color.EG.errorLine, lineWidth: 2))
            }
            if let error = model.recipientError {
                Text(error)
                    .font(.egCaption)
                    .foregroundStyle(Color.EG.errorText)
            }
        }
    }

    private func chosenRecipient(_ recipient: PostAuthor) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                initialAvatar(recipient.nickname)
                Text(recipient.nickname)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Button("바꾸기") { model.clearRecipient() }
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color(hex: "#2F6E55"))
                    .disabled(model.isSubmitting)
            }
            Text("봉인하면 \(recipient.nickname)님에게 도착 알림이 가요. 받은 사람이 열기 전에는 나도 내용을 볼 수 없어요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
    }

    private var recipientSearch: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.EG.textSecondary)
                TextField("닉네임으로 찾기", text: $model.recipientQuery)
                    .font(.egBody(15))
                    .foregroundStyle(Color.EG.textTitle)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { runSearch(now: true) }
                if model.isSearching { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Capsule().fill(Color.EG.surfaceInput))
            .overlay(Capsule().stroke(Color.EG.outline, lineWidth: 2))
            .onChange(of: model.recipientQuery) { _, _ in runSearch(now: false) }

            Text("에버가든에 가입한 사람만 닉네임으로 찾을 수 있어요. 닉네임을 정확히 적어 주세요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !model.searchResults.isEmpty {
                VStack(spacing: 6) {
                    ForEach(model.searchResults) { profile in searchRow(profile) }
                }
            } else if let nickname = model.searchedNickname, nickname == model.trimmedRecipientQuery {
                Text("'\(nickname)' 닉네임을 찾지 못했어요.")
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textSecondary)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceSunken))
            }
        }
    }

    private func searchRow(_ profile: PublicProfile) -> some View {
        let isMe = model.isMe(profile.userId)
        return HStack(spacing: 10) {
            initialAvatar(profile.nickname)
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.nickname)
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                if isMe {
                    Text("나예요 · '나에게'를 골라 주세요")
                        .font(.egBody(12))
                        .foregroundStyle(Color.EG.textPlaceholder)
                }
            }
            Spacer(minLength: 0)
            if !isMe {
                Button("고르기") { model.choose(profile) }
                    .buttonStyle(.eg(.primary, size: .small))
            }
        }
        .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 8))
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.lineSoft, lineWidth: 2))
    }

    private func initialAvatar(_ nickname: String) -> some View {
        Text(String(nickname.prefix(1)))
            .font(.egBody(13, .bold))
            .foregroundStyle(Color.EG.textTitle)
            .frame(width: 34, height: 34)
            .background(Circle().fill(Color(hex: "#F9D58C")))
            .overlay(Circle().stroke(Color.EG.outline, lineWidth: 2))
            .accessibilityHidden(true)
    }

    /// 글자를 멈추고 잠깐 뒤에 찾아요 (정확히 같은 닉네임만 나와서 글자마다 찾을 필요 없음)
    private func runSearch(now: Bool) {
        searchTask?.cancel()
        searchTask = Task {
            if !now { try? await Task.sleep(for: .milliseconds(450)) }
            guard !Task.isCancelled else { return }
            await model.searchRecipient()
        }
    }

    // MARK: - 사진

    private var photos: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("담을 사진")
                    .font(.egLabel)
                    .foregroundStyle(Color.EG.textBody)
                Text("\(model.photos.count) / \(TimeCapsuleCreateModel.photoLimit)")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .monospacedDigit()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.photos, id: \.self) { item in
                        photoTile(item)
                    }
                    if model.photos.count < TimeCapsuleCreateModel.photoLimit {
                        PhotosPicker(selection: $model.photos, maxSelectionCount: TimeCapsuleCreateModel.photoLimit,
                                     selectionBehavior: .ordered, matching: .images,
                                     preferredItemEncoding: .current) {
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(Color.EG.textSecondary)
                                .frame(width: 76, height: 76)
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(Color(hex: "#A88E76"), style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .disabled(model.isSubmitting)
                        .accessibilityLabel("사진 추가")
                    }
                }
                .padding(.vertical, 6)
                .padding(.trailing, 6)
            }
            .padding(.vertical, -6)
            Text("고르기만 해 두면 봉인할 때 올라가요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
        }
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
            .disabled(model.isSubmitting)
            .offset(x: 10, y: -10)
            .accessibilityLabel("사진 빼기")
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - 편지

    private var letter: some View {
        let error = model.contentError
        let over = model.content.count > TimeCapsuleCreateModel.contentLimit
        return VStack(alignment: .leading, spacing: 8) {
            Text(model.letterTitle)
                .font(.egLabel)
                .foregroundStyle(Color.EG.textBody)
            TextField(model.letterTitle, text: $model.content,
                      prompt: Text(model.isToOther ? "열어 볼 날의 \(model.recipient?.nickname ?? "")님에게 하고 싶은 말을 적어 주세요"
                                   : model.sendsToOther ? "그날의 너에게 하고 싶은 말을 적어 주세요"
                                   : "그날의 나에게 하고 싶은 말을 적어 주세요").foregroundStyle(Color.EG.textPlaceholder),
                      axis: .vertical)
                .font(.egBody(15))
                .foregroundStyle(Color.EG.textTitle)
                .lineSpacing(5)
                .lineLimit(4...)
                .focused($contentFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(error != nil || over ? Color.EG.errorInput : Color.EG.surfaceInput))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(error != nil || over ? Color.EG.errorLine
                                  : (contentFocused ? Color.EG.outline : Color.EG.lineMuted), lineWidth: 2))
                .onChange(of: model.content) { _, _ in model.clearServerError("content") }
                .accessibilityLabel(model.letterTitle)
            HStack(alignment: .top) {
                if let error {
                    Text(error)
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.errorText)
                }
                Spacer()
                Text("\(model.content.count)/\(TimeCapsuleCreateModel.contentLimit)")
                    .font(.egCaption)
                    .monospacedDigit()
                    .foregroundStyle(over ? Color.EG.errorText : Color.EG.textSecondary)
            }
        }
    }

    // MARK: - 열리는 조건

    private var condition: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("언제 열릴까요?")
                    .font(.egLabel)
                    .foregroundStyle(Color.EG.textBody)
                Text("하나만 고를 수 있어요")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
            }
            HStack(spacing: 8) {
                modeButton("날짜가 되면", selected: model.unlockType == .date) { model.unlockType = .date }
                modeButton("그 장소에 가면", selected: model.unlockType == .location) { model.unlockType = .location }
            }
            Group {
                switch model.unlockType {
                case .date: datePanel
                case .location: placePanel
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: "#FFFAF2")))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(model.conditionError == nil ? Color(hex: "#E2D3C1") : Color.EG.errorLine, lineWidth: 2))
            if let error = model.conditionError {
                Text(error)
                    .font(.egCaption)
                    .foregroundStyle(Color.EG.errorText)
            }
        }
    }

    private func modeButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.egDisplay(17))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: selected ? "#F4A9A3" : "#FFFAF2")))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Color.EG.outline : Color(hex: "#DCCBB8"), lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isSubmitting)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var datePanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("열리는 날짜")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.textBody)
                Spacer()
                DatePicker("열리는 날짜", selection: $model.unlockDate, in: model.earliestDate..., displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "ko_KR"))
                    .environment(\.timeZone, APIDateCoding.timeZone)
                    .tint(Color(hex: "#C2554B"))
            }
            Text("\(model.isToOther ? "그날이 되면 받는 사람에게 알려 드려요" : "그날이 되면 알림으로 알려 드려요") · \(CapsuleText.span(from: DateOnly.today.startOfDay(), to: DateOnly(model.unlockDate).startOfDay())) 뒤")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
        }
    }

    private var placePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { pickingPlace = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 15, weight: .semibold))
                    Text(model.place.map { $0.name?.isEmpty == false ? $0.name! : "지도에서 고른 곳" } ?? "장소 고르기")
                        .font(.egBody(15, .bold))
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(model.place == nil ? "찾기" : "지도에서 변경")
                        .font(.egBody(12))
                        .foregroundStyle(Color.EG.textSecondary)
                }
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#F1E8DB")))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(hex: "#DCCBB8"), lineWidth: 2))
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.isSubmitting)

            HStack(spacing: 6) {
                Text("반경")
                    .font(.egBody(13, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .padding(.trailing, 4)
                ForEach(TimeCapsuleCreateModel.radii, id: \.self) { meters in
                    let selected = model.radius == meters
                    Button { model.radius = meters } label: {
                        Text(CapsuleText.meters(Double(meters)))
                            .font(.egBody(13, .bold))
                            .foregroundStyle(Color(hex: "#3B2A1E"))
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .background(Capsule().fill(Color(hex: selected ? "#8CC47E" : "#FFFAF2")))
                            .overlay(Capsule().strokeBorder(selected ? Color.EG.outline : Color(hex: "#DCCBB8"), lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isSubmitting)
                    .accessibilityAddTraits(selected ? [.isSelected] : [])
                }
            }
            Text(model.isToOther ? "받는 사람이 그 근처에서 앱을 열면 열려요. 백그라운드 위치는 쓰지 않아요."
                 : "그 근처에서 앱을 열면 열려요. 백그라운드 위치는 쓰지 않아요.")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 아래

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Text(statusText)
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .monospacedDigit()
            Button {
                contentFocused = false
                Task {
                    if let created = await model.submit() {
                        onCreated(created)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if model.isSubmitting { ProgressView().tint(Color(hex: "#3B2A1E")) }
                    Text(model.isSubmitting ? (model.isToOther ? "보내는 중…" : "묻는 중…")
                         : (model.isToOther ? "봉인하고 보내기" : "봉인하고 묻기"))
                }
                .font(.egDisplay(20))
                .foregroundStyle(Color(hex: "#3B2A1E"))
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(Capsule().fill(Color(hex: "#F4A9A3")))
                .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                .background(Capsule().fill(Color.EG.outline).offset(y: 4))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(model.isSubmitting)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background {
            Color.EG.background
                .overlay(alignment: .top) { Rectangle().fill(Color(hex: "#E2D3C1")).frame(height: 2) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private var statusText: String {
        guard model.isSubmitting else {
            return model.isToOther ? "봉인하면 받는 사람이 열 때까지 나도 내용을 볼 수 없어요"
                : "봉인하면 열릴 때까지 내용을 볼 수 없어요"
        }
        switch model.upload.phase {
        case .preparing, .uploading:
            return "사진 \(model.upload.total)장 올리는 중 · \(Int((model.upload.progress * 100).rounded()))%"
        default:
            return "캡슐을 봉인하는 중이에요"
        }
    }
}
