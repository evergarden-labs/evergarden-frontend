//
//  ArchiveMediaViewer.swift
//  evergarden
//
//  사진 · 영상 크게 보기 — 아카이브 순서대로 옆으로 넘겨요. 영상은 그 자리에서 재생
//
import AVKit
import SwiftUI

struct ArchiveMediaViewer: View {
    let items: [ArchiveItem]
    @State private var current: Int64
    @Environment(\.dismiss) private var dismiss

    init(items: [ArchiveItem], startId: Int64) {
        self.items = items
        _current = State(initialValue: startId)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            TabView(selection: $current) {
                ForEach(items) { item in
                    ViewerPage(item: item, isCurrent: item.itemId == current)
                        .tag(item.itemId)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)

            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.white.opacity(0.15)))
                }
                .accessibilityLabel("닫기")
                Spacer()
                if let index = items.firstIndex(where: { $0.itemId == current }) {
                    Text("\(index + 1) / \(items.count)")
                        .font(.egBody(13, .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }
}

private struct ViewerPage: View {
    let item: ArchiveItem
    let isCurrent: Bool
    @State private var player: AVPlayer?

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 60)
            Group {
                if item.media.type == .video {
                    VideoPlayer(player: player)
                        .aspectRatio(item.media.aspectRatio ?? 9.0 / 16, contentMode: .fit)
                } else {
                    AsyncImage(url: item.media.url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFit()
                        } else if phase.error != nil {
                            Image(systemName: "photo").font(.system(size: 40)).foregroundStyle(.white.opacity(0.5))
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 6) {
                if let caption = item.caption {
                    Text(caption)
                        .font(.egBody(15))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
                if let taken = item.media.takenAt {
                    Text(taken.formatted(.dateTime.year().month().day().hour().minute()
                        .locale(Locale(identifier: "ko_KR"))))
                        .font(.egBody(12))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
        .onAppear {
            if item.media.type == .video, player == nil { player = AVPlayer(url: item.media.url) }
        }
        .onChange(of: isCurrent) { _, current in
            if !current { player?.pause() }
        }
        .onDisappear { player?.pause() }
    }
}
