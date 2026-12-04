//
//  RegionCatalog.swift
//  evergarden
//
//  전체 지역 목록 (GET /regions — ADR-073). 285건뿐이라 한 번 받아 두고 앱 안에서 찾습니다.
//  일정 만들기·수정(PLAN-01·04), 장소 검색(PLAN-06), 지역별 피드(COMM-02)에서 같이 씁니다.
//
//  화면 이름: 시/도는 "제주특별자치도", 시군구는 "제주 제주시"처럼 시/도 줄임말을 앞에 붙임
//
import Foundation
import Observation

// MARK: - 모델 · 요청

/// 지역 목록 한 줄. RegionSummary + 상위 시/도 코드 + 중심 좌표
nonisolated struct RegionListItem: Decodable, Hashable, Sendable, Identifiable {
    let code: String
    let name: String
    let level: RegionSummary.Level
    /// 시군구면 속한 시/도 코드, 시/도면 nil
    let parentCode: String?
    let centerLat: Double
    let centerLng: Double

    var id: String { code }

    var summary: RegionSummary { RegionSummary(code: code, name: name, level: level) }
}

nonisolated extension APIRequest where Payload == [RegionListItem], Meta == EmptyMeta {
    /// 지역 목록 (코드 오름차순, 페이지 없음). level·parentCode로 거를 수 있음
    static func regions(level: RegionSummary.Level? = nil, parentCode: String? = nil) -> Self {
        var query: [URLQueryItem] = []
        if let level { query.append(URLQueryItem(name: "level", value: level.rawValue)) }
        if let parentCode { query.append(URLQueryItem(name: "parentCode", value: parentCode)) }
        return .get("/regions", query: query)
    }
}

// MARK: - 앱 전체에서 하나만 두는 목록

@Observable
final class RegionCatalog {
    static let shared = RegionCatalog()

    enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .idle
    private(set) var items: [RegionListItem] = []
    private(set) var error: APIError?

    /// 코드로 찾기 (이름 표시가 목록을 받은 뒤 다시 그려지도록 관찰 대상)
    private var byCode: [String: RegionListItem] = [:]
    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// 미리보기용
    init(preview items: [RegionListItem]) {
        self.client = .shared
        apply(items)
    }

    /// 아직 안 받았거나 실패했으면 받음
    func loadIfNeeded() async {
        guard phase == .idle || phase == .failed else { return }
        phase = .loading
        do {
            apply(try await client.data(.regions()))
            error = nil
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { phase = .idle; return }
            error = apiError
            phase = .failed
        } catch {
            phase = .idle
        }
    }

    private func apply(_ list: [RegionListItem]) {
        items = list
        byCode = Dictionary(list.map { ($0.code, $0) }, uniquingKeysWith: { first, _ in first })
        phase = .loaded
    }

    // MARK: - 이름

    /// "제주특별자치도" / "제주 제주시". 목록을 아직 못 받았으면 받은 이름 그대로
    func displayName(_ region: RegionSummary) -> String {
        guard region.level == .sigungu,
              let parent = byCode[region.code]?.parentCode.flatMap({ byCode[$0] }) else {
            return region.name
        }
        return "\(Self.shortName(parent.name)) \(region.name)"
    }

    /// 시군구가 속한 시/도 (목록을 아직 못 받았으면 nil)
    func parent(of region: RegionSummary) -> RegionListItem? {
        byCode[region.code]?.parentCode.flatMap { byCode[$0] }
    }

    /// 시/도 줄임말: "제주특별자치도" → "제주", "경상남도" → "경남"
    static func shortName(_ sido: String) -> String {
        if let known = shortNames[sido] { return known }
        for suffix in ["특별자치도", "특별자치시", "특별시", "광역시", "도"] where sido.hasSuffix(suffix) {
            return String(sido.dropLast(suffix.count))
        }
        return sido
    }

    private static let shortNames: [String: String] = [
        "충청북도": "충북", "충청남도": "충남",
        "경상북도": "경북", "경상남도": "경남",
        "전라북도": "전북", "전라남도": "전남",
        "전북특별자치도": "전북", "전남광주통합특별시": "전남광주",
    ]

    // MARK: - 찾기

    /// 이름으로 찾기. 띄어쓰기는 무시하고, "제주 제주" · "경남 통영" · "해운대"처럼 찾을 수 있음
    /// 시/도가 먼저, 이름이 검색어로 시작하는 것이 먼저
    func search(_ query: String, limit: Int = 30) -> [RegionListItem] {
        let needle = Self.normalized(query)
        guard !needle.isEmpty else { return [] }

        let matches = items.compactMap { item -> (item: RegionListItem, rank: Int)? in
            let name = Self.normalized(item.name)
            var keys = [name]
            if item.level == .sido {
                keys.append(Self.normalized(Self.shortName(item.name)))
            } else if let parent = item.parentCode.flatMap({ byCode[$0] }) {
                keys.append(Self.normalized(Self.shortName(parent.name)) + name)
                keys.append(Self.normalized(parent.name) + name)
            }
            guard keys.contains(where: { $0.contains(needle) }) else { return nil }
            let prefix = keys.contains { $0.hasPrefix(needle) }
            return (item, (item.level == .sido ? 0 : 2) + (prefix ? 0 : 1))
        }
        return matches
            .sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.item.code < $1.item.code }
            .prefix(limit)
            .map(\.item)
    }

    private static func normalized(_ text: String) -> String {
        text.filter { !$0.isWhitespace }.lowercased()
    }
}
