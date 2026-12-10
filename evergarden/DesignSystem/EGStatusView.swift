//
//  EGStatusView.swift
//  evergarden
//
//  화면 전체를 바꾸는 상태 표시 (디자인 '공통 오류 · 빈 화면', COMMON-03/04/06/07)
//  - EGErrorStateView: API 오류 종류(APIError.kind)에 맞는 그림 · 문구 · 버튼
//  - EGEmptyStateView: 목록이 비었을 때
//  - EGLoadingView: 처음 불러오는 중
//
//  입력 오류(400)는 입력칸 아래, 중복 요청(409)은 토스트로 보여주므로 여기서 다루지 않습니다.
//
import SwiftUI

// MARK: - 오류

struct EGErrorStateView: View {
    let error: APIError
    /// '다시 시도' (네트워크·서버·외부 장애)
    var retry: (() -> Void)? = nil
    /// '이전 화면으로' (없음·권한 없음). nil이면 버튼을 숨김
    var back: (() -> Void)? = nil

    var body: some View {
        let content = Self.content(for: error.kind, serverMessage: error.serverError?.message)
        EGStateLayout(
            tint: content.tint,
            title: content.title,
            message: content.message,
            grayMascot: true
        ) {
            if content.canRetry, let retry {
                Button("다시 시도", action: retry)
                    .buttonStyle(.eg(.primary, size: .small, fullWidth: true))
            } else if let back {
                Button("이전 화면으로", action: back)
                    .buttonStyle(.eg(.primary, size: .small, fullWidth: true))
            }
        }
    }

    struct Content {
        let tint: Color
        let title: String
        let message: String
        let canRetry: Bool
    }

    static func content(for kind: APIError.Kind, serverMessage: String?) -> Content {
        switch kind {
        case .network:
            return Content(tint: .EG.infoTint, title: "인터넷 연결이 끊겼어요",
                           message: "와이파이나 데이터를 확인하고\n다시 시도해 주세요.", canRetry: true)
        case .externalUnavailable:
            return Content(tint: .EG.warningTint, title: "관광 정보를 잠깐 못 불러와요",
                           message: "한국관광공사 서비스가\n응답하지 않아요.", canRetry: true)
        case .notFound:
            return Content(tint: .EG.surfaceSunken, title: "찾을 수 없어요",
                           message: "삭제됐거나 없는 페이지예요.", canRetry: false)
        case .forbidden:
            return Content(tint: .EG.surfaceSunken, title: "볼 수 없는 페이지예요",
                           message: "다른 사람의 비공개 기록이거나\n권한이 없어요.", canRetry: false)
        case .server, .unauthorized, .invalidInput, .conflict, .cancelled:
            return Content(tint: .EG.errorTint, title: "잠시 문제가 생겼어요",
                           message: serverMessage ?? "저희 쪽 문제예요. 잠시 후\n다시 시도해 주세요.", canRetry: true)
        }
    }
}

// MARK: - 작은 오류 띠

/// 배경을 가리지 않는 작은 오류 카드 — 정원처럼 그림이 바탕인 화면의 아래쪽에 띄워요
struct EGErrorBanner: View {
    let error: APIError
    var retry: (() -> Void)? = nil

    var body: some View {
        let content = EGErrorStateView.content(for: error.kind, serverMessage: error.serverError?.message)
        HStack(spacing: 12) {
            Image(systemName: error.kind == .network ? "wifi.exclamationmark" : "exclamationmark.triangle")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Color.EG.textTitle)
                .frame(width: 40, height: 40)
                .background(Circle().fill(content.tint))
                .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(content.title)
                    .font(.egBody(15, .bold))
                    .foregroundStyle(Color.EG.textTitle)
                // 인터넷 끊김은 카드에 맞게 짧게
                Text(error.kind == .network ? "와이파이나 데이터를 확인해 주세요." : content.message.replacingOccurrences(of: "\n", with: " "))
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if content.canRetry, let retry {
                Button("다시 시도", action: retry)
                    .buttonStyle(.eg(.primary, size: .small))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
    }
}

// MARK: - 빈 목록

/// 스크롤 목록이 비었을 때 빈 화면을 헤더 아래 이만큼 띄워서 위쪽에 둬요.
/// (화면 높이만큼 칸을 잡고 가운데 두면, 세로가 긴 폰일수록 아래로 내려가 보여요)
let egEmptyStateTop: CGFloat = 56

struct EGEmptyStateView<Actions: View>: View {
    let title: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    init(title: String, message: String, @ViewBuilder actions: @escaping () -> Actions = { EmptyView() }) {
        self.title = title
        self.message = message
        self.actions = actions
    }

    var body: some View {
        EGStateLayout(tint: .EG.greenTint, title: title, message: message, grayMascot: false, actions: actions)
    }
}

// MARK: - 불러오는 중

struct EGLoadingView: View {
    var body: some View {
        ProgressView()
            .controlSize(.large)
            .tint(Color.EG.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityLabel("불러오는 중")
    }
}

// MARK: - 공통 배치

/// 둥근 네모 안 마스코트 + 제목 + 설명 + 버튼
private struct EGStateLayout<Actions: View>: View {
    let tint: Color
    let title: String
    let message: String
    let grayMascot: Bool
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(spacing: 10) {
            Image("mascot_fairy")
                .resizable()
                .interpolation(.none)
                .scaledToFit()
                .frame(width: 64, height: 64)
                .grayscale(grayMascot ? 0.7 : 0)
                .frame(width: 86, height: 86)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(tint))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))
                .accessibilityHidden(true)

            Text(title)
                .font(.egDisplay(19, relativeTo: .title3))
                .foregroundStyle(Color.EG.textTitle)
                .accessibilityAddTraits(.isHeader)

            Text(message)
                .font(.egCaptionSmall)
                .lineSpacing(4)
                .foregroundStyle(Color.EG.textSecondary)

            actions()
                .padding(.top, 6)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 260)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview("상태 화면") {
    let _ = EGFont.registerAll()
    ScrollView(.horizontal) {
        HStack(spacing: 0) {
            EGErrorStateView(error: .network(URLError(.notConnectedToInternet)), retry: {})
                .frame(width: 300, height: 420)
            EGErrorStateView(error: .server(status: 404, error: ServerError(code: .tripNotFound, message: "", details: nil)), back: {})
                .frame(width: 300, height: 420)
            EGEmptyStateView(title: "아직 여행 계획이 없어요", message: "새 일정을 만들어 보세요.") {
                Button("+ 새 일정") {}.buttonStyle(.eg(.confirm, size: .small))
            }
            .frame(width: 300, height: 420)
            EGLoadingView().frame(width: 300, height: 420)
        }
    }
    .egPixelBackground(.planner)
}
