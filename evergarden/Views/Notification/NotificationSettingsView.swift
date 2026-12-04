//
//  NotificationSettingsView.swift
//  evergarden
//
//  알림 설정 — 디자인 캔버스 '알림 설정' (NOTI-03)
//  마이페이지 메뉴 '알림 설정'으로 들어와요. 종류별 켜기 · 끄기, 경고는 잠겨 있어요
//
import SwiftUI

struct NotificationSettingsView: View {
    @State private var model = NotificationSettingsModel()
    @State private var toast: EGToast?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            content
        }
        .egPixelBackground(.my)
        .toolbar(.hidden, for: .navigationBar)
        .egHidesTabBar()
        .task { await model.load() }
        .onChange(of: model.transientMessage) { _, message in
            guard let message else { return }
            toast = EGToast(message)
            model.transientMessage = nil
        }
        .egToast($toast, bottomInset: 32)
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("뒤로")

            Text("알림 설정")
                .font(.egDisplay(26))
                .foregroundStyle(Color.EG.textBody)
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            EGLoadingView()
        case .failed:
            if let error = model.error {
                EGErrorStateView(error: error, retry: { Task { await model.load() } }, back: { dismiss() })
            }
        case .loaded:
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("받고 싶은 알림만 켜 두세요. 끈 알림은 저장되지 않아서, 나중에 다시 켜도 그동안의 알림은 볼 수 없어요.")
                        .font(.egBody(14))
                        .lineSpacing(5)
                        .foregroundStyle(Color.EG.textSecondary)
                        .padding(.horizontal, 22)
                        .padding(.bottom, 16)

                    VStack(spacing: 10) {
                        ForEach(model.settings, id: \.type) { setting in
                            NotificationSettingRow(setting: setting, isSaving: model.saving.contains(setting.type)) { on in
                                Task { await model.set(setting.type, enabled: on) }
                            }
                        }
                    }
                    .padding(.horizontal, 16)

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 14, weight: .semibold))
                            .padding(.top, 2)
                            .accessibilityHidden(true)
                        Text("지금은 앱 안 알림만 있어요. 휴대폰 푸시 알림이 생기면 시간대 설정도 함께 추가돼요.")
                            .font(.egBody(13))
                            .lineSpacing(4)
                    }
                    .foregroundStyle(Color.EG.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.surfaceSunken))
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
                }
            }
            .refreshable { await model.load() }
        }
    }
}

// MARK: - 한 줄

private struct NotificationSettingRow: View {
    let setting: NotificationSetting
    let isSaving: Bool
    let onChange: (Bool) -> Void

    private var locked: Bool { !setting.editable }

    var body: some View {
        HStack(spacing: 12) {
            Image(setting.type.iconName)
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 34, height: 34)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(setting.type.iconBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(setting.type.settingTitle)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textBody)
                Text(setting.type.settingDescription)
                    .font(.egBody(13))
                    .lineSpacing(3)
                    .foregroundStyle(Color(hex: "#5E4636"))
                if locked {
                    Label("계정 보호를 위해 끌 수 없어요", systemImage: "lock")
                        .font(.egBody(12, .bold))
                        .foregroundStyle(Color(hex: "#A0521A"))
                        .labelStyle(SmallIconLabelStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)

            Toggle(setting.type.settingTitle, isOn: Binding(get: { setting.enabled }, set: onChange))
                .labelsHidden()
                .toggleStyle(EGSwitchStyle(title: setting.type.settingTitle))
                .disabled(locked || isSaving)
                .accessibilityHint(locked ? "계정 보호를 위해 끌 수 없어요" : "")
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(locked ? Color.EG.surfaceSunken : Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(locked ? Color.EG.lineSoft : Color.EG.outline, lineWidth: 2))
    }
}

private struct SmallIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 11, weight: .bold))
            configuration.title
        }
    }
}

/// 디자인 '알림 설정' 스위치 — 56×32, 2px 갈색 테두리, 켜면 초록 · 끄면 연한 베이지
private struct EGSwitchStyle: ToggleStyle {
    /// 읽기 도구가 읽을 이름
    let title: String
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? Color(hex: "#8CC47E") : Color.EG.lineSoft)
                    .overlay(Capsule().strokeBorder(Color.EG.outline, lineWidth: 2))
                Circle()
                    .fill(Color.EG.surface)
                    .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                    .frame(width: 24, height: 24)
                    .padding(4)
            }
            .frame(width: 56, height: 32)
            .animation(.easeOut(duration: 0.15), value: configuration.isOn)
            .opacity(isEnabled ? 1 : 0.6)
            .frame(minWidth: 56, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(configuration.isOn ? "켬" : "끔")
        .accessibilityAddTraits(.isButton)
    }
}
