//
//  EGTextField.swift
//  evergarden
//
//  입력칸 (디자인 규칙: 진한 테두리는 써도 되지만 그림자는 없음)
//
//  - EGTextField:   이름 · 닉네임 같은 한 줄 입력. 위에 라벨, 아래에 안내/오류/성공 문구
//  - EGSearchField: 둥근 검색창. 돋보기 + 지우기 버튼
//
//  오류 표시 규칙 (공통 오류 · COMMON-01):
//  서버의 400 INVALID_REQUEST `details.fields[]`는 화면 전체를 바꾸지 않고
//  해당 칸 바로 아래에 빨간 글씨로 보여줍니다. → `message: .error("...")`
//
import SwiftUI

enum EGFieldMessage: Equatable {
    /// 회색 안내 문구
    case hint(String)
    /// 빨간 오류 문구 + 빨간 테두리
    case error(String)
    /// 초록 확인 문구 + 초록 테두리
    case success(String)
}

struct EGTextField: View {
    let label: String?
    @Binding var text: String
    var placeholder: String = ""
    var message: EGFieldMessage? = nil
    /// 글자 수 제한. 넣으면 오른쪽에 `n/최대` 표시
    var maxLength: Int? = nil

    @FocusState private var focused: Bool

    init(_ label: String?,
         text: Binding<String>,
         placeholder: String = "",
         message: EGFieldMessage? = nil,
         maxLength: Int? = nil) {
        self.label = label
        self._text = text
        self.placeholder = placeholder
        self.message = message
        self.maxLength = maxLength
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label {
                Text(label)
                    .font(.egLabel)
                    .foregroundStyle(Color.EG.textBody)
            }

            HStack(spacing: 8) {
                TextField(
                    label ?? placeholder,
                    text: $text,
                    prompt: Text(placeholder).foregroundStyle(Color.EG.textPlaceholder)
                )
                .font(.egBody(15))
                .foregroundStyle(Color.EG.textTitle)
                .focused($focused)
                .onChange(of: text) { _, newValue in
                    if let maxLength, newValue.count > maxLength {
                        text = String(newValue.prefix(maxLength))
                    }
                }

                if let maxLength {
                    Text("\(text.count)/\(maxLength)")
                        .font(.egCaption)
                        .foregroundStyle(Color.EG.textSecondary)
                        .monospacedDigit()
                        .accessibilityLabel("\(maxLength)자 중 \(text.count)자")
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(fieldShape.fill(fill))
            .overlay(fieldShape.strokeBorder(border, lineWidth: 2))
            // 포커스 표시: 바깥에 초록 테두리 (온보딩 시안의 input:focus)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.EG.buttonConfirm, lineWidth: 3)
                    .padding(-5)
                    .opacity(focused ? 1 : 0)
            )
            .contentShape(fieldShape)
            .onTapGesture { focused = true }

            if let message {
                messageView(message)
            }
        }
        .animation(.easeOut(duration: 0.15), value: focused)
        .animation(.easeOut(duration: 0.15), value: message)
    }

    private var fieldShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    private var fill: Color {
        if case .error = message { return .EG.errorInput }
        return .EG.surfaceInput
    }

    private var border: Color {
        switch message {
        case .error: return .EG.errorLine
        case .success: return .EG.buttonConfirm
        default: return .EG.outline
        }
    }

    @ViewBuilder
    private func messageView(_ message: EGFieldMessage) -> some View {
        switch message {
        case .hint(let text):
            Text(text)
                .font(.egCaptionSmall)
                .foregroundStyle(Color.EG.textSecondary)
                .padding(.horizontal, 4)
        case .error(let text):
            Label {
                Text(text)
            } icon: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .heavy))
            }
            .font(.egBody(12, .bold, relativeTo: .caption))
            .foregroundStyle(Color.EG.errorEmphasis)
            .labelStyle(EGTightLabelStyle())
            .padding(.horizontal, 4)
            .accessibilityLabel("오류: \(text)")
        case .success(let text):
            Label {
                Text(text)
            } icon: {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .heavy))
            }
            .font(.egBody(13, .medium, relativeTo: .subheadline))
            .foregroundStyle(Color.EG.green)
            .labelStyle(EGTightLabelStyle())
            .padding(.horizontal, 4)
        }
    }
}

/// 아이콘과 글자 사이를 좁게 붙이는 라벨
private struct EGTightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

// MARK: - 검색창

struct EGSearchField: View {
    @Binding var text: String
    var placeholder: String = "검색"
    var onSubmit: () -> Void = {}

    init(text: Binding<String>, placeholder: String = "검색", onSubmit: @escaping () -> Void = {}) {
        self._text = text
        self.placeholder = placeholder
        self.onSubmit = onSubmit
    }

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.EG.textSecondary)
                .accessibilityHidden(true)

            TextField(
                placeholder,
                text: $text,
                prompt: Text(placeholder).foregroundStyle(Color.EG.textPlaceholder)
            )
            .font(.egBody(14, relativeTo: .callout))
            .foregroundStyle(Color.EG.textTitle)
            .focused($focused)
            .submitLabel(.search)
            .onSubmit(onSubmit)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.EG.lineDashed)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, text.isEmpty ? 14 : 6)
        .frame(minHeight: 46)
        .background(Capsule().fill(Color.EG.surfaceInput))
        .overlay(Capsule().strokeBorder(focused ? Color.EG.outline : Color.EG.lineMuted, lineWidth: 2))
        .contentShape(Capsule())
        .onTapGesture { focused = true }
    }
}

#Preview("입력칸") {
    @Previewable @State var name = "제주 겨울 여행"
    @Previewable @State var nick = "바다_정원사!"
    @Previewable @State var okNick = "바다정원사"
    @Previewable @State var query = ""
    let _ = EGFont.registerAll()

    ScrollView {
        VStack(alignment: .leading, spacing: 22) {
            EGTextField("이름", text: $name, placeholder: "여행 이름")
            EGTextField("닉네임", text: $nick, placeholder: "예) 바다정원사",
                        message: .error("한글·영문·숫자만 쓸 수 있어요"), maxLength: 20)
            EGTextField("닉네임", text: $okNick, placeholder: "예) 바다정원사",
                        message: .success("사용할 수 있는 닉네임이에요"), maxLength: 20)
            EGTextField(nil, text: .constant(""), placeholder: "안내 문구가 있는 칸",
                        message: .hint("한글·영문·숫자 1~20자"))
            EGSearchField(text: $query, placeholder: "시·도나 시·군·구로 찾기")
        }
        .padding(20)
    }
    .background(Color.EG.background)
}
