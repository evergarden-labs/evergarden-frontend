//
//  ArchiveUploadCard.swift
//  evergarden
//
//  사진 올리기 진행 카드 — 아카이브 화면 아래쪽에 떠 있어요.
//  올리는 중엔 진행 막대, 끝나면 결과와 못 넣은 이유, 실패하면 다시 시도 버튼
//
import SwiftUI

struct ArchiveUploadCard: View {
    let upload: ArchiveMediaUpload
    var onRetry: (() -> Void)?
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                icon
                Text(upload.statusText)
                    .font(.egBody(14, .bold))
                    .foregroundStyle(Color.EG.textBody)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !upload.isRunning {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Color.EG.textSecondary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("닫기")
                }
            }

            if upload.isRunning {
                PixelProgressBar(value: upload.progress)
                    .accessibilityLabel("올리는 중")
                    .accessibilityValue("\(Int(upload.progress * 100))퍼센트")
            }

            // 이유가 같은 건 한 줄로
            let reasons = Dictionary(grouping: upload.skipped, by: \.reason)
            if !upload.isRunning, !reasons.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(reasons.keys.sorted(), id: \.self) { reason in
                        let count = reasons[reason]?.count ?? 0
                        Text("· \(reason)\(count > 1 ? " (\(count)장)" : "")")
                            .font(.egBody(12))
                            .foregroundStyle(Color.EG.textSecondary)
                    }
                }
            }

            if case .failed = upload.phase, let onRetry {
                Button("다시 시도", action: onRetry)
                    .buttonStyle(.eg(.secondary, size: .small))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.EG.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.EG.outline, lineWidth: 2))
        .shadow(color: Color.EG.outline.opacity(0.18), radius: 0, x: 0, y: 3)
        .animation(.easeOut(duration: 0.2), value: upload.phase)
    }

    @ViewBuilder
    private var icon: some View {
        switch upload.phase {
        case .finished:
            Image(systemName: upload.skipped.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(upload.skipped.isEmpty ? Color.EG.green : Color.EG.warningLine)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.EG.errorLine)
        default:
            PixelArt("pixel_icon_archive").frame(width: 22, height: 22)
        }
    }
}

/// 칸이 나뉜 픽셀 진행 막대
private struct PixelProgressBar: View {
    let value: Double
    private let cells = 20

    var body: some View {
        let filled = Int((min(max(value, 0), 1) * Double(cells)).rounded(.down))
        HStack(spacing: 2) {
            ForEach(0..<cells, id: \.self) { index in
                Rectangle()
                    .fill(index < filled ? Color.EG.buttonConfirm : Color.EG.surfaceMuted)
                    .frame(height: 10)
            }
        }
        .padding(3)
        .background(Rectangle().fill(Color.EG.surfaceInput))
        .overlay(Rectangle().stroke(Color.EG.outline, lineWidth: 2))
        .animation(.linear(duration: 0.15), value: filled)
    }
}
