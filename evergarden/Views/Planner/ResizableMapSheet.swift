//
//  ResizableMapSheet.swift
//  evergarden
//
//  지도 위로 끌어올렸다 내렸다 하는 시트 (일정 상세 · 주변 추천) — 안드로이드 ResizableSheet.kt와 같아요
//  시트 맨 위 손잡이 줄이나 제목(`.sheetDragHandle(_:)`을 붙인 곳)을 끌면 원하는 높이에서 멈춰요.
//  손잡이를 누르면 끝까지 펼침 ↔ 처음 높이.
//
import SwiftUI

/// 시트를 끄는 동작. 시트 안의 제목 등에 `.sheetDragHandle(handle)`로 붙여요
struct SheetDragHandle {
    fileprivate let changed: (CGFloat) -> Void
    fileprivate let ended: () -> Void
}

extension View {
    /// 여기를 위아래로 끌면 시트 높이가 바뀌어요
    func sheetDragHandle(_ handle: SheetDragHandle) -> some View {
        contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .global)
                    .onChanged { handle.changed($0.translation.height) }
                    .onEnded { _ in handle.ended() }
            )
    }
}

struct ResizableMapSheet<MapContent: View, Overlay: View, Sheet: View>: View {
    /// 처음 시트 윗변 (안전 영역 위쪽부터)
    let defaultTop: CGFloat
    /// 가장 펼쳤을 때 윗변 (위 버튼 바로 아래)
    let minTop: CGFloat
    /// 가장 접었을 때도 남기는 시트 높이
    let minSheetHeight: CGFloat
    /// 시트 내용이 이보다 작아지지 않게 — 더 줄이면 찌그러지지 않고 아래쪽이 화면 밖으로 가려져요
    var contentMinHeight: CGFloat = 0
    /// 뒤에 깔리는 지도. 받는 값은 처음 높이에서 시트가 가리는 아래쪽 높이 (지도 카메라 여백용)
    @ViewBuilder let map: (_ coveredBottom: CGFloat) -> MapContent
    /// 지도 위 · 시트 바로 위 칸에 얹는 것 (요약, 축척 등). 시트를 따라 움직여요
    @ViewBuilder let overlay: () -> Overlay
    @ViewBuilder let sheet: (_ handle: SheetDragHandle) -> Sheet

    @State private var top: CGFloat?
    @State private var dragStart: CGFloat?

    var body: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let maxTop = max(minTop, height - minSheetHeight)
            // 짧은 폰에서도 목록이 조금은 보이게 — 처음 높이가 너무 아래면 올려요
            let startTop = min(max(defaultTop, minTop), max(minTop, min(maxTop, height - 300)))
            let current = min(max(top ?? startTop, minTop), maxTop)
            let handle = SheetDragHandle(
                changed: { translation in
                    if dragStart == nil { dragStart = current }
                    top = min(max((dragStart ?? current) + translation, minTop), maxTop)
                },
                ended: { dragStart = nil }
            )

            ZStack(alignment: .top) {
                map(height - startTop)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(edges: .top)

                VStack(spacing: 0) {
                    // 지도 칸은 비워 두어 지도를 움직일 수 있게
                    Color.clear
                        .frame(height: current)
                        // 많이 펼쳐 위 칸이 좁아지면 위 버튼과 겹치지 않게 숨겨요
                        .overlay { overlay().opacity(current > minTop + 160 ? 1 : 0) }
                        .animation(.easeOut(duration: 0.15), value: current > minTop + 160)
                        .allowsHitTesting(false)

                    sheet(handle)
                        .frame(height: max(height - current, contentMinHeight), alignment: .top)
                        .overlay(alignment: .top) {
                            grip(handle: handle, startTop: startTop, current: current)
                        }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }

    /// 손잡이 — 시트 맨 위 가로 전체를 끌 수 있고, 막대는 가운데
    private func grip(handle: SheetDragHandle, startTop: CGFloat, current: CGFloat) -> some View {
        Capsule()
            .fill(Color.EG.outline.opacity(0.45))
            .frame(width: 44, height: 5)
            .padding(.top, 7)
            .frame(maxWidth: .infinity, minHeight: 24, alignment: .top)
            .sheetDragHandle(handle)
            .onTapGesture {
                // 많이 펼쳐져 있으면 처음 높이로, 아니면 끝까지 펼쳐요
                withAnimation(.spring(duration: 0.3)) {
                    top = current <= (minTop + startTop) / 2 ? startTop : minTop
                }
            }
            .accessibilityElement()
            .accessibilityLabel("목록 크기 조절")
            .accessibilityHint("두 번 탭하면 목록을 펼치거나 줄여요")
            .accessibilityAddTraits(.isButton)
    }
}
