//
//  ReportSheet.swift
//  evergarden
//
//  게시물 · 댓글 · 답글 신고 (COMM-10 · COMM-18) — 디자인 캔버스 'ReportSheet'
//  - 무엇을 신고하는지 한 줄 → 사유 고르기(라디오) → 기타면 설명(필수, 200자) → 신고하기
//  - 이미 신고한 것(409 ALREADY_REPORTED)이면 노란 안내를 띄우고 고르기를 막아요
//  - 접수되면 시트를 닫고 onDone (상세가 토스트를 띄워요). 바로 지워지지 않고 운영자가 검토해요
//  - 신고한 사람은 상대에게 알려지지 않아요
//
import Observation
import SwiftUI

/// 무엇을 신고하는지
enum ReportTarget: Hashable, Identifiable {
    case post(id: Int64, author: String, excerpt: String)
    case comment(id: Int64, author: String, excerpt: String)
    case reply(id: Int64, author: String, excerpt: String)

    var id: String {
        switch self {
        case .post(let id, _, _): "p\(id)"
        case .comment(let id, _, _): "c\(id)"
        case .reply(let id, _, _): "r\(id)"
        }
    }

    var title: String {
        switch self {
        case .post: "게시물 신고"
        case .comment: "댓글 신고"
        case .reply: "답글 신고"
        }
    }

    /// '바다정원사님의 게시물 · 국밥에서 노을까지, 부산'
    var subject: String {
        switch self {
        case .post(_, let author, let excerpt): "\(author)님의 게시물 · \(Self.short(excerpt))"
        case .comment(_, let author, let excerpt): "\(author)님의 댓글 · \"\(Self.short(excerpt))\""
        case .reply(_, let author, let excerpt): "\(author)님의 답글 · \"\(Self.short(excerpt))\""
        }
    }

    /// '글이에요' · '댓글이에요' · '답글이에요'
    var noun: String {
        switch self {
        case .post: "글"
        case .comment: "댓글"
        case .reply: "답글"
        }
    }

    private static func short(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        return line.count > 24 ? String(line.prefix(24)) + "…" : line
    }
}

@Observable
final class ReportModel {
    let target: ReportTarget
    var reason: ReportReason?
    var detail = ""
    private(set) var isWorking = false
    /// 이미 신고했어요 — 고르기를 막아요
    private(set) var alreadyReported = false
    /// 신고 대상이 그 사이 지워졌어요
    private(set) var targetGone = false
    private(set) var problem: String?

    static let maxDetailLength = 200

    @ObservationIgnored private let client: APIClient

    init(target: ReportTarget, client: APIClient = .shared) {
        self.target = target
        self.client = client
    }

    private var trimmedDetail: String { detail.trimmingCharacters(in: .whitespacesAndNewlines) }

    var detailProblem: String? {
        guard reason == .etc else { return nil }
        if trimmedDetail.isEmpty { return "기타를 고르면 설명을 꼭 적어 주세요" }
        if trimmedDetail.count > Self.maxDetailLength { return "\(Self.maxDetailLength)자까지 쓸 수 있어요" }
        return nil
    }

    var canSubmit: Bool {
        reason != nil && detailProblem == nil && !isWorking && !alreadyReported && !targetGone
    }

    /// 접수되면 true
    func submit() async -> Bool {
        guard canSubmit, let reason else { return false }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        let body = ReportBody(reason: reason, detail: reason == .etc ? trimmedDetail : nil)
        do {
            switch target {
            case .post(let id, _, _): _ = try await client.data(.reportPost(id: id, body))
            case .comment(let id, _, _): _ = try await client.data(.reportComment(id: id, body))
            case .reply(let id, _, _): _ = try await client.data(.reportReply(id: id, body))
            }
            return true
        } catch let error as APIError {
            guard error.kind != .cancelled else { return false }
            switch error.code {
            case .alreadyReported:
                alreadyReported = true
            case .postNotFound, .commentNotFound:
                targetGone = true
                problem = "이미 지워진 \(target.noun)이라 신고할 수 없어요."
            default:
                problem = error.fieldErrors["detail"] ?? error.userMessage
            }
            return false
        } catch {
            problem = "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
            return false
        }
    }
}

struct ReportSheet: View {
    let onDone: () -> Void

    @State private var model: ReportModel
    @FocusState private var detailFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(target: ReportTarget, onDone: @escaping () -> Void) {
        self.onDone = onDone
        _model = State(initialValue: ReportModel(target: target))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.target.subject)
                .font(.egBody(13))
                .foregroundStyle(Color.EG.textSecondary)
                .lineLimit(2)
                .padding(.top, -4)

            if model.alreadyReported {
                (Text("이미 신고한 \(model.target.noun)이에요.").bold()
                    + Text(" 같은 \(model.target.noun)은 한 번만 신고할 수 있어요. 운영자가 검토하고 있어요."))
                    .font(.egBody(12))
                    .foregroundStyle(Color(hex: "#7A4E0E"))
                    .lineSpacing(3)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: "#FFF1C9")))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color(hex: "#C98A2E"), lineWidth: 2))
            }

            reasons
                .disabled(model.alreadyReported || model.targetGone)
                .opacity(model.alreadyReported ? 0.45 : 1)

            if model.reason == .etc, !model.alreadyReported {
                detailField
            }

            if let problem = model.problem {
                Label(problem, systemImage: "exclamationmark.circle.fill")
                    .font(.egBody(13))
                    .foregroundStyle(Color.EG.textBody)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.EG.errorTint))
            }

            Button {
                Task {
                    if await model.submit() {
                        dismiss()
                        onDone()
                    }
                }
            } label: {
                Text(model.isWorking ? "신고하는 중…" : "신고하기")
            }
            .buttonStyle(.eg(.primary, size: .large, fullWidth: true))
            .disabled(!model.canSubmit)
            .opacity(model.alreadyReported ? 0.45 : 1)
            .padding(.top, 2)

            Text("신고한 사람은 상대에게 알려지지 않아요")
                .font(.egBody(12))
                .foregroundStyle(Color.EG.textSecondary)
                .frame(maxWidth: .infinity)
        }
        .animation(.easeOut(duration: 0.2), value: model.reason)
        .animation(.easeOut(duration: 0.2), value: model.alreadyReported)
    }

    private var reasons: some View {
        VStack(spacing: 6) {
            ForEach(ReportReason.allCases) { reason in
                let selected = model.reason == reason
                Button {
                    model.reason = reason
                    if reason == .etc { detailFocused = true }
                } label: {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(selected ? Color.EG.buttonDanger : Color(hex: "#FFFAF2"))
                            .overlay(Circle().strokeBorder(Color(hex: "#FFFAF2"), lineWidth: 5))
                            .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: 2))
                            .frame(width: 20, height: 20)
                        Text(reason.label)
                            .font(.egBody(14, .bold))
                            .foregroundStyle(Color.EG.textTitle)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(selected ? Color(hex: "#FFFAF2") : Color(hex: "#F7F0E4")))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(selected ? Color.EG.outline : Color(hex: "#E2D3C1"), lineWidth: 2))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("신고 사유")
    }

    private var detailField: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .bottomTrailing) {
                TextField("어떤 점이 문제인지 적어 주세요", text: $model.detail, axis: .vertical)
                    .font(.egBody(14))
                    .foregroundStyle(Color.EG.textTitle)
                    .lineLimit(3...5)
                    .focused($detailFocused)
                    .padding(.bottom, 16)
                    .onChange(of: model.detail) { _, text in
                        if text.count > ReportModel.maxDetailLength {
                            model.detail = String(text.prefix(ReportModel.maxDetailLength))
                        }
                    }
                Text("\(model.detail.count)/\(ReportModel.maxDetailLength)")
                    .font(.egBody(12))
                    .foregroundStyle(Color.EG.textSecondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 70, alignment: .top)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.EG.outline, lineWidth: 2))

            if let problem = model.detailProblem {
                Text(problem)
                    .font(.egBody(12))
                    .foregroundStyle(Color(hex: "#A0521A"))
            }
        }
    }
}
