//
//  PostComposeModel.swift
//  evergarden
//
//  게시물 쓰기 상태 (COMM-04)
//  - 무엇을 공유할지: 코스 · 아카이브 · 둘 다 (아무것도 안 고르는 경우는 토글로 막아요 — INVALID_SHARE_TARGET)
//  - 코스는 내 일정에서, 아카이브는 내가 만든(OWNER) 것에서만 골라요. 남의 것은 서버가 403
//  - 코스를 공유하면 지역은 서버가 일정에서 뽑고, 코스 없이 올리면 지역을 꼭 골라야 해요 (REGION_REQUIRED)
//  - '둘 다'에서 코스를 고르면 연결된 아카이브를(반대도) 비어 있을 때 같이 채워 줘요
//  - 사진을 10장까지 붙일 수 있어요 (ADR-080). 올리기를 누르면 먼저 올리고, 그 mediaId로 글을 올려요
//
import Foundation
import ImageIO
import Observation
import PhotosUI
import SwiftUI

@Observable
final class PostComposeModel {
    enum Kind: String, CaseIterable, Identifiable {
        case course = "코스"
        case archive = "아카이브"
        case both = "둘 다"

        var id: String { rawValue }
        var includesCourse: Bool { self != .archive }
        var includesArchive: Bool { self != .course }
    }

    enum ListPhase: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    var kind: Kind = .both
    var course: TripSummary?
    var archive: ArchiveSummary?
    var regions: [RegionSummary] = []
    var content = ""
    /// 붙일 사진 — 고른 순서 그대로
    var photos: [PhotosPickerItem] = [] {
        didSet { Task { await loadPreviews() } }
    }
    /// 고른 사진 미리보기 (작게 줄인 것)
    private(set) var previews: [PhotosPickerItem: UIImage] = [:]
    /// 사진 올리기 진행
    let upload = ArchiveMediaUpload()

    /// 고르기 시트에 보여 줄 내 일정 · 내 아카이브
    private(set) var trips: [TripSummary] = []
    private(set) var archives: [ArchiveSummary] = []
    private(set) var tripsPhase: ListPhase = .idle
    private(set) var archivesPhase: ListPhase = .idle

    private(set) var isPosting = false
    /// 올리기 실패 안내 (토스트)
    var transientMessage: String?

    static let maxContentLength = PostDetailModel.maxContentLength
    static let maxRegions = 5
    /// 서버와 같은 한도 (ADR-080)
    static let photoLimit = 10
    /// 목록을 끝까지 받되 너무 많으면 여기까지만 (고르기 시트용)
    private static let maxPages = 5

    @ObservationIgnored private let client: APIClient
    /// 열 때 미리 골라 둔 코스 — 그대로면 '버릴까요?'를 묻지 않아요
    @ObservationIgnored private let presetCourse: TripSummary?

    /// - course: 일정 상세에서 '코스 공유'로 열 때 미리 골라 둘 코스.
    ///   연결된 아카이브가 있으면 '둘 다'로 열고, 아카이브 목록을 받은 뒤 내가 만든 것이면 같이 골라요
    init(course: TripSummary? = nil, client: APIClient = .shared) {
        self.client = client
        presetCourse = course
        if let course {
            self.course = course
            kind = course.linkedArchiveId == nil ? .course : .both
        }
    }

    // MARK: - 상태

    var needsRegion: Bool { !kind.includesCourse }
    private var trimmedContent: String { content.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isContentOver: Bool { content.count > Self.maxContentLength }

    /// 올리기를 누를 수 없는 이유 (버튼 힌트 · 아래 안내에 써요). 다 됐으면 nil
    var missing: String? {
        if kind.includesCourse && course == nil { return "공유할 코스를 골라 주세요" }
        if kind.includesArchive && archive == nil { return "공유할 아카이브를 골라 주세요" }
        if needsRegion && regions.isEmpty { return "여행 지역을 골라 주세요" }
        if trimmedContent.isEmpty { return "한마디를 써 주세요" }
        if isContentOver { return "\(Self.maxContentLength)자까지 쓸 수 있어요" }
        return nil
    }

    var canPost: Bool { missing == nil && !isPosting }

    /// 닫을 때 버릴지 물어볼 만큼 뭔가 했는지
    var hasChanges: Bool {
        let courseChanged = course?.tripId != presetCourse?.tripId
        // 미리 고른 코스의 연결 아카이브를 자동으로 고른 것도 손대지 않은 걸로 봐요
        let archiveChanged = archive != nil && archive?.archiveId != presetCourse?.linkedArchiveId
        return courseChanged || archiveChanged || !regions.isEmpty || !trimmedContent.isEmpty || !photos.isEmpty
    }

    func removePhoto(_ item: PhotosPickerItem) {
        photos.removeAll { $0 == item }
    }

    // MARK: - 고르기

    func pick(course trip: TripSummary) {
        course = trip
        // 둘 다 공유 중이고 아카이브가 비어 있으면 연결된 아카이브를 같이 (내가 만든 것일 때만)
        if kind == .both, archive == nil, let linked = trip.linkedArchiveId,
           let match = archives.first(where: { $0.archiveId == linked && $0.myRole == .owner }) {
            archive = match
        }
    }

    func pick(archive item: ArchiveSummary) {
        archive = item
        if kind == .both, course == nil, let linked = item.linkedTripId,
           let match = trips.first(where: { $0.tripId == linked }) {
            course = match
        }
    }

    func loadTripsIfNeeded() async {
        guard tripsPhase == .idle || tripsPhase == .failed else { return }
        tripsPhase = .loading
        do {
            var all: [TripSummary] = []
            var page = 1
            while page <= Self.maxPages {
                let result = try await client.page(.trips(page: page, size: 50))
                all += result.items
                guard result.meta.hasNext else { break }
                page += 1
            }
            trips = all
            tripsPhase = .loaded
        } catch let error as APIError {
            if error.kind != .cancelled { tripsPhase = .failed } else { tripsPhase = .idle }
        } catch {
            tripsPhase = .failed
        }
    }

    func loadArchivesIfNeeded() async {
        guard archivesPhase == .idle || archivesPhase == .failed else { return }
        archivesPhase = .loading
        do {
            var all: [ArchiveSummary] = []
            var cursor: String?
            for _ in 0..<Self.maxPages {
                let result = try await client.cursorPage(.archives(cursor: cursor, size: 50))
                all += result.items
                guard result.meta.hasNext, let next = result.meta.nextCursor else { break }
                cursor = next
            }
            // 함께 만드는 남의 아카이브는 공유할 수 없어요
            archives = all.filter { $0.myRole == .owner }
            archivesPhase = .loaded
            // 미리 골라 둔 코스의 연결 아카이브 — 내 것이 아니면(공동 편집 참여) 코스만 공유
            if kind == .both, archive == nil, let course, let linked = course.linkedArchiveId {
                if let match = archives.first(where: { $0.archiveId == linked }) {
                    archive = match
                } else {
                    kind = .course
                }
            }
        } catch let error as APIError {
            if error.kind != .cancelled { archivesPhase = .failed } else { archivesPhase = .idle }
        } catch {
            archivesPhase = .failed
        }
    }

    // MARK: - 올리기

    /// 성공하면 올린 게시물
    func post() async -> PostDetail? {
        guard canPost else { return nil }
        isPosting = true
        defer { isPosting = false }

        // 1. 사진 올리기 — 한 장도 못 올렸으면 글도 올리지 않아요 (사진 없이 올라가면 놀라니까)
        var mediaIds: [Int64] = []
        if !photos.isEmpty {
            mediaIds = await upload.upload(photos)
            if mediaIds.isEmpty {
                if case .failed(let message) = upload.phase { transientMessage = message }
                else { transientMessage = "사진을 올리지 못했어요. 잠시 후 다시 시도해 주세요." }
                return nil
            }
        }

        // 2. 글 올리기
        let body = PostCreateBody(
            content: trimmedContent,
            tripId: kind.includesCourse ? course?.tripId : nil,
            archiveId: kind.includesArchive ? archive?.archiveId : nil,
            regionCodes: needsRegion ? regions.map(\.code) : nil,
            mediaIds: mediaIds.isEmpty ? nil : mediaIds)
        do {
            let posted = try await client.data(.createPost(body))
            let skipped = upload.skipped.count
            if skipped > 0 { transientMessage = "사진 \(skipped)장은 넣지 못했어요" }
            return posted
        } catch let error as APIError {
            guard error.kind != .cancelled else { return nil }
            switch error.code {
            case .tripNotFound:
                course = nil
                tripsPhase = .idle
                transientMessage = "그 사이 지워진 코스예요. 다시 골라 주세요."
            case .archiveNotFound:
                archive = nil
                archivesPhase = .idle
                transientMessage = "그 사이 지워진 아카이브예요. 다시 골라 주세요."
            case .notResourceOwner:
                transientMessage = "내가 만든 코스 · 아카이브만 공유할 수 있어요."
            case .regionRequired:
                transientMessage = "코스 없이 올리려면 여행 지역을 골라 주세요."
            case .mediaNotFound, .invalidMediaFormat:
                transientMessage = "사진을 붙이지 못했어요. 사진을 다시 골라 주세요."
            default:
                transientMessage = error.userMessage
            }
            return nil
        } catch {
            transientMessage = "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
            return nil
        }
    }

    // MARK: - 사진 미리보기

    private func loadPreviews() async {
        let wanted = Set(photos)
        previews = previews.filter { wanted.contains($0.key) }
        for item in photos where previews[item] == nil {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = Self.thumbnail(data, maxPixel: 240) else { continue }
            // 고르는 사이에 빠졌을 수 있어요
            if photos.contains(item) { previews[item] = image }
        }
    }

    private nonisolated static func thumbnail(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
