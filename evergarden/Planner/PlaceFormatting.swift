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

    /// 검색 화면 분류 칩 (시안: 전체 · 관광지 · 음식점 · 숙박 · 문화시설)
    static let filters: [(title: String, contentTypeId: String?)] = [
        ("전체", nil), ("관광지", "12"), ("음식점", "39"), ("숙박", "32"), ("문화시설", "14"),
        ("레포츠", "28"), ("쇼핑", "38"), ("축제·행사", "15"),
    ]
}

/// 관광공사 글(소개 · 이용시간 · 휴무일 · 전화)에 섞인 HTML 태그를 걷어냄
nonisolated enum TourText {
    static func clean(_ raw: String?) -> String? {
        guard var text = raw else { return nil }
        text = text.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, char) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: entity, with: char)
        }
        text = text.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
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

    /// 방문 순서대로 이은 총 이동 거리(미터) — 서버 코스 지도(PLAN-10)와 같은 직선 기준 (ADR-043)
    static func total(_ places: [PlaceSummary]) -> Double {
        zip(places, places.dropFirst()).reduce(0) { $0 + meters($1.0, $1.1) }
    }

    /// 이동 반경: 장소들의 가운데에서 가장 먼 장소까지. 장소가 없으면 nil
    static func radius(_ places: [PlaceSummary]) -> (center: CLLocationCoordinate2D, meters: Double)? {
        guard !places.isEmpty else { return nil }
        let center = CLLocationCoordinate2D(
            latitude: places.map(\.lat).reduce(0, +) / Double(places.count),
            longitude: places.map(\.lng).reduce(0, +) / Double(places.count))
        let origin = CLLocation(latitude: center.latitude, longitude: center.longitude)
        let farthest = places.map { origin.distance(from: CLLocation(latitude: $0.lat, longitude: $0.lng)) }.max() ?? 0
        return (center, farthest)
    }
}

extension PlaceSummary {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }
}
