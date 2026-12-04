//
//  PlaceFormatting.swift
//  evergarden
//
//  장소 분류 이름과 직선거리 (ADR-043 — 이동 거리는 직선 거리로 계산)
//
import CoreLocation
import Foundation

nonisolated enum PlaceCategory {
    /// 콘텐츠랩 contentTypeId → 화면 이름
    static func name(for contentTypeId: String?) -> String? {
        switch contentTypeId {
        case "12": return "관광지"
        case "14": return "문화시설"
        case "15": return "축제·행사"
        case "25": return "여행코스"
        case "28": return "레포츠"
        case "32": return "숙박"
        case "38": return "쇼핑"
        case "39": return "음식점"
        default: return nil
        }
    }
}

nonisolated enum GeoDistance {
    /// 두 장소 사이 직선거리(미터)
    static func meters(_ a: PlaceSummary, _ b: PlaceSummary) -> Double {
        CLLocation(latitude: a.lat, longitude: a.lng)
            .distance(from: CLLocation(latitude: b.lat, longitude: b.lng))
    }

    /// "850m" / "1.2km"
    static func text(meters: Double) -> String {
        meters < 1000 ? "\(Int(meters.rounded()))m" : String(format: "%.1fkm", meters / 1000)
    }
}

extension PlaceSummary {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
}
