//
//  EGTabBarVisibility.swift
//  evergarden
//
//  하단 탭 바를 숨길지 정합니다. 상세·편집처럼 시안에 탭 바가 없는 화면에서
//  `.egHidesTabBar()`를 붙이면 그 화면이 떠 있는 동안 탭 바가 사라집니다.
//  (여러 화면이 겹쳐 떠도 마지막 화면이 닫힐 때까지 숨김 유지)
//
import Observation
import SwiftUI

@Observable
final class EGTabBarVisibility {
    private var hiddenCount = 0

    var isVisible: Bool { hiddenCount == 0 }

    fileprivate func hide() { hiddenCount += 1 }
    fileprivate func show() { hiddenCount = max(0, hiddenCount - 1) }
}

private struct EGHidesTabBarModifier: ViewModifier {
    @Environment(EGTabBarVisibility.self) private var tabBar: EGTabBarVisibility?
    @State private var isHiding = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !isHiding, let tabBar else { return }
                isHiding = true
                withAnimation(.easeOut(duration: 0.2)) { tabBar.hide() }
            }
            .onDisappear {
                guard isHiding, let tabBar else { return }
                isHiding = false
                withAnimation(.easeOut(duration: 0.2)) { tabBar.show() }
            }
    }
}

extension View {
    /// 이 화면이 떠 있는 동안 하단 탭 바를 숨깁니다
    func egHidesTabBar() -> some View {
        modifier(EGHidesTabBarModifier())
    }
}
