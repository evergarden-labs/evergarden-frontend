//
//  SharedPreviewModels.swift
//  evergarden
//
//  게시물에 공유된 코스 · 아카이브 미리보기 상태 (COMM-03)
//  - 서버가 게시물을 거쳐서만 원본을 보여 줘요 (GET /posts/{id}/course · /archive)
//  - 원본이나 게시물이 그 사이 지워졌으면(404) '삭제된 …' 화면으로
//
import Foundation
import Observation

enum SharedPreviewPhase: Equatable {
    case loading
    case loaded
    case failed(APIError)
    /// 원본이나 게시물이 지워졌어요
    case gone

    /// 오류 내용은 비교하지 않아요 (화면이 바뀌는 단계만 보면 돼요)
    static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.loading, .loading), (.loaded, .loaded), (.failed, .failed), (.gone, .gone): true
        default: false
        }
    }
}

@Observable
final class SharedCourseModel {
    let postId: Int64
    private(set) var phase: SharedPreviewPhase = .loading
    private(set) var trip: TripDetail?
    var selectedDay = 1

    @ObservationIgnored private let client: APIClient

    init(postId: Int64, client: APIClient = .shared) {
        self.postId = postId
        self.client = client
    }

    var days: [TripDay] { trip?.days ?? [] }
    var currentDay: TripDay? { days.first { $0.dayNumber == selectedDay } ?? days.first }

    func load() async {
        if trip == nil { phase = .loading }
        do {
            trip = try await client.data(.sharedCourse(postId: postId))
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            phase = (error.code == .postNotFound || error.code == .tripNotFound) ? .gone : .failed(error)
        } catch {}
    }
}

@Observable
final class SharedArchiveModel {
    let postId: Int64
    private(set) var phase: SharedPreviewPhase = .loading
    private(set) var archive: SharedArchivePreview?
    private(set) var pages: [ArchivePage] = []
    var currentPage = 0

    @ObservationIgnored private let client: APIClient

    init(postId: Int64, client: APIClient = .shared) {
        self.postId = postId
        self.client = client
    }

    var items: [ArchiveItem] { pages.flatMap(\.items) }

    var subtitle: String {
        guard let archive else { return "" }
        return ArchiveDetailText.subtitle(start: archive.startDate, end: archive.endDate, items: archive.items)
    }

    func load() async {
        if archive == nil { phase = .loading }
        do {
            let preview = try await client.data(.sharedArchive(postId: postId))
            archive = preview
            pages = ArchivePaging.pages(theme: preview.theme, items: preview.items, decorations: preview.decorations)
            currentPage = min(currentPage, max(0, pages.count - 1))
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            phase = (error.code == .postNotFound || error.code == .archiveNotFound) ? .gone : .failed(error)
        } catch {}
    }
}
