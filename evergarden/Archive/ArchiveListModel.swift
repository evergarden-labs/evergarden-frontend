//
//  ArchiveListModel.swift
//  evergarden
//
//  아카이브 목록 · 검색 화면의 상태 (ARCH-03 · ARCH-04)
//  - 커서 방식 목록이지만 화면은 테마별 책장이라, 끝까지 한꺼번에 받아 둡니다(최대 maxPages × 50개).
//  - 검색창 한 칸으로 이름과 여행 기간을 같이 찾아요.
//    "2026", "2026.12", "2026-7", "2026년 12월"처럼 연·월이면 기간과 이름 둘 다로 찾아 합쳐요
//    ("2025 가을 기록"을 "2025"로도 찾을 수 있게). 아니면 이름 검색만
//  - 사진 주소(coverImageUrl)는 1시간 뒤 만료되는 S3 서명 주소라 화면에 들어올 때마다 새로 받아요.
//
//  상태 처리 규칙은 PlannerListModel과 같아요:
//  처음 불러오기 실패 → 화면 전체 오류 / 목록이 있는데 실패 → 토스트
//
import Observation
import SwiftUI

@Observable
final class ArchiveListModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(APIError.Kind)
    }

    /// 테마 필터 — nil이면 전체
    var themeFilter: ArchiveTheme?

    private(set) var phase: Phase = .loading
    /// 내 아카이브 전체 (서버 순서 그대로)
    private(set) var archives: [ArchiveSummary] = []
    private(set) var error: APIError?
    /// 목록이 있는 상태에서 난 실패 (토스트로)
    var transientMessage: String?

    // 검색
    /// 지금 보여주는 검색어. nil이면 검색 중 아님
    private(set) var searchQuery: ArchiveSearchQuery?
    private(set) var searchResults: [ArchiveSummary] = []
    private(set) var isSearching = false
    private(set) var searchError: APIError?

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let maxPages = 10

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// 미리보기용
    init(preview archives: [ArchiveSummary]) {
        self.client = .shared
        self.archives = archives
        self.phase = .loaded
    }

    // MARK: - 화면에 쓰는 묶음

    /// 지금 보여줄 목록 (검색 중이면 검색 결과)
    var visible: [ArchiveSummary] {
        searchQuery == nil ? archives : searchResults
    }

    /// 책장에 올릴 테마 순서 — 필터가 있으면 그 테마만
    var shelves: [ArchiveTheme] {
        themeFilter.map { [$0] } ?? ArchiveTheme.allCases
    }

    func archives(in theme: ArchiveTheme) -> [ArchiveSummary] {
        visible.filter { $0.theme == theme }
    }

    // MARK: - 불러오기

    func loadIfNeeded() async {
        guard archives.isEmpty, phase != .loaded else { return }
        await reload()
    }

    /// 화면에 다시 들어올 때 · 당겨서 새로고침 · 만들거나 지운 뒤
    func reload() async {
        if archives.isEmpty { phase = .loading }
        do {
            archives = try await fetchAll { cursor in .archives(cursor: cursor, size: PageSize.max) }
            error = nil
            phase = .loaded
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled else { return }
            if archives.isEmpty {
                error = apiError
                phase = .failed(apiError.kind)
            } else {
                transientMessage = apiError.userMessage
            }
        } catch {}
        if let searchQuery { await search(searchQuery) }
    }

    /// 검색창 글자가 바뀔 때 (화면에서 잠깐 기다렸다가 부름). 빈 글자면 검색을 끔
    func search(text: String) async {
        guard let query = ArchiveSearchQuery(text: text) else {
            searchQuery = nil
            searchResults = []
            searchError = nil
            return
        }
        await search(query)
    }

    private func search(_ query: ArchiveSearchQuery) async {
        searchQuery = query
        isSearching = true
        defer { isSearching = false }
        do {
            // 기간 결과를 먼저, 이름으로만 걸린 것을 뒤에
            var found: [ArchiveSummary] = []
            if query.isPeriod {
                found = try await fetchAll { cursor in
                    .searchArchives(keyword: nil, from: query.from, to: query.to, cursor: cursor, size: PageSize.max)
                }
            }
            let byName = try await fetchAll { cursor in
                .searchArchives(keyword: query.keyword, cursor: cursor, size: PageSize.max)
            }
            let known = Set(found.map(\.id))
            found += byName.filter { !known.contains($0.id) }
            guard searchQuery == query else { return }
            searchResults = found
            searchError = nil
        } catch let apiError as APIError {
            guard apiError.kind != .cancelled, searchQuery == query else { return }
            searchResults = []
            searchError = apiError
        } catch {}
    }

    /// 방금 만든 아카이브를 바로 넣음 (서버 목록 순서와 같게 맨 앞)
    func insert(_ archive: ArchiveSummary) {
        archives.removeAll { $0.id == archive.id }
        archives.insert(archive, at: 0)
        phase = .loaded
    }

    /// 상세에서 지운 아카이브를 바로 뺌
    func remove(archiveId: Int64) {
        archives.removeAll { $0.id == archiveId }
        searchResults.removeAll { $0.id == archiveId }
    }

    private func fetchAll(_ request: (String?) -> APIRequest<[ArchiveSummary], CursorMeta>) async throws -> [ArchiveSummary] {
        var all: [ArchiveSummary] = []
        var cursor: String?
        for _ in 0..<maxPages {
            let page = try await client.cursorPage(request(cursor))
            let known = Set(all.map(\.id))
            all += page.items.filter { !known.contains($0.id) }
            guard page.meta.hasNext, let next = page.meta.nextCursor else { break }
            cursor = next
        }
        return all
    }
}

// MARK: - 검색어

/// 검색창 한 칸을 이름 검색 또는 기간 검색으로 바꿈
nonisolated struct ArchiveSearchQuery: Equatable, Sendable {
    /// 이름 검색어 — 항상 있음
    var keyword: String
    var from: DateOnly?
    var to: DateOnly?
    /// 화면 안내용 — "2026년 12월"
    var periodLabel: String?

    init?(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        keyword = String(trimmed.prefix(60))
        if let period = Self.period(trimmed) {
            from = period.from
            to = period.to
            periodLabel = period.label
        }
    }

    var isPeriod: Bool { from != nil }

    /// "2026" · "2026.12" · "2026-7" · "2026/07" · "2026년 12월" · "2026년"
    static func period(_ text: String) -> (from: DateOnly, to: DateOnly, label: String)? {
        let pattern = #"^(\d{4})\s*(?:년)?\s*(?:[.\-/]?\s*(\d{1,2})\s*(?:월)?)?\.?$"#
        guard let match = text.firstMatch(of: try! Regex(pattern)),
              let yearText = match.output[1].substring, let year = Int(yearText),
              (1900...2100).contains(year) else { return nil }
        if let monthText = match.output[2].substring, let month = Int(monthText) {
            guard (1...12).contains(month) else { return nil }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = APIDateCoding.timeZone
            let first = DateOnly(year: year, month: month, day: 1)
            let days = calendar.range(of: .day, in: .month, for: first.startOfDay())?.count ?? 28
            return (first, DateOnly(year: year, month: month, day: days), "\(year)년 \(month)월")
        }
        return (DateOnly(year: year, month: 1, day: 1), DateOnly(year: year, month: 12, day: 31), "\(year)년")
    }
}

// MARK: - 표시

nonisolated enum ArchiveFormatting {
    /// "2026.12.19 – 12.20" · 하루면 "2026.10.11" · 사진에 촬영 정보가 없으면 nil
    static func period(_ start: DateOnly?, _ end: DateOnly?) -> String? {
        guard let start else { return nil }
        let head = String(format: "%04d.%02d.%02d", start.year, start.month, start.day)
        guard let end, end != start else { return head }
        if end.year != start.year {
            return head + " – " + String(format: "%04d.%02d.%02d", end.year, end.month, end.day)
        }
        return head + " – " + String(format: "%02d.%02d", end.month, end.day)
    }
}
