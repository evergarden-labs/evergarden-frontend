//
//  PlannerMapParts.swift
//  evergarden
//
//  지도 + 아래 시트로 된 플래너 화면들(일정 상세 · 주변 추천 · AI 순서 정리)이 같이 쓰는 조각
//
import MapKit
import SwiftUI

/// 지도 위 번호 핀
struct CoursePin: View {
    let number: Int
    var fill: Color = Color.EG.buttonPrimary
    var textColor: Color = Color.EG.textTitle
    var size: CGFloat = 34

    var body: some View {
        Text("\(number)")
            .font(.egDisplay(size * 0.53, relativeTo: .headline))
            .foregroundStyle(textColor)
            .frame(width: size, height: size)
            .background(Circle().fill(fill))
            .overlay(Circle().strokeBorder(Color.EG.outline, lineWidth: size >= 30 ? 3 : 2))
    }
}

extension View {
    /// 지도 아래에서 올라온 시트 모양 (위 모서리 둥글게 + 굵은 윤곽선)
    func plannerMapSheet() -> some View {
        self
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(
                UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                    .fill(Color.EG.background)
                    .ignoresSafeArea(edges: .bottom)
            )
            .overlay(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous)
                    .stroke(Color.EG.outline, lineWidth: 3)
                    .frame(height: 60)
                    .mask(alignment: .top) { Rectangle().frame(height: 31) }
            }
    }
}

extension MKMapRect {
    /// 좌표들을 모두 덮는 사각형. 한 곳뿐이면 그 둘레 `minimumMeters`
    init?(covering coordinates: [CLLocationCoordinate2D], minimumMeters: Double = 1_000) {
        guard let first = coordinates.first else { return nil }
        let points = coordinates.map(MKMapPoint.init)
        let minX = points.map(\.x).min()!, maxX = points.map(\.x).max()!
        let minY = points.map(\.y).min()!, maxY = points.map(\.y).max()!
        let minSide = minimumMeters * MKMapPointsPerMeterAtLatitude(first.latitude)
        let width = max(maxX - minX, minSide), height = max(maxY - minY, minSide)
        self.init(x: (minX + maxX - width) / 2, y: (minY + maxY - height) / 2, width: width, height: height)
    }

    /// 사방으로 비율만큼 넓힘 (핀이 가장자리에 붙지 않게)
    func padded(by ratio: Double) -> MKMapRect {
        insetBy(dx: -size.width * ratio, dy: -size.height * ratio)
    }
}
