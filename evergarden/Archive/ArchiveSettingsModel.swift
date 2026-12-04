//
//  ArchiveSettingsModel.swift
//  evergarden
//
//  아카이브 설정 (ARCH-02 이름 · 테마 · 디자인 / ARCH-17 일정 연결 · 해제 / ARCH-09 삭제)
//  - 고친 것은 '저장'을 눌러야 보내요. 바뀐 것만 보내고, 결과는 보기 화면 모델에 바로 넣어요
//  - 이름 · 테마 · 디자인은 함께 만드는 사람도 바꿀 수 있어요. 공동 편집이 끝나면 못 바꿔요
//  - 일정 연결 · 삭제는 만든 사람만 (공동 편집이 끝나도 돼요)
//  - 테마를 바꾸면 사진을 보던 순서대로 새 테마 장수 · 자리에 다시 놓아요
//    (책은 한 쪽에 한 장만 그려서, 자리를 그대로 두면 사진이 가려져요). 사진 · 캡션 · 스티커는 그대로
//
import Observation
import SwiftUI

@Observable
final class ArchiveSettingsModel {
    let archive: ArchiveDetailModel

    var title: String
    var theme: ArchiveTheme
    var designKey: String
    /// 연결할 일정. nil이면 연결 안 함
    var tripId: Int64?

    private(set) var trips: [TripSummary] = []
    private(set) var tripsFailed = false
    private(set) var isSaving = false
    private(set) var isDeleting = false
    var titleProblem: String?
    var serverProblem: (title: String, message: String)?

    /// 테마를 바꾼 뒤 사진 자리 저장이 실패했으면 다음 저장 때 다시 해요
    @ObservationIgnored private var pendingRepack: [ArchiveItem]?
    @ObservationIgnored private let client: APIClient

    init(archive: ArchiveDetailModel, client: APIClient = .shared) {
        self.archive = archive
        self.client = client
        title = archive.title
        theme = archive.theme
        designKey = archive.designKey
        tripId = archive.detail?.linkedTripId
    }

    // MARK: - 화면에 쓰는 값

    var isOwner: Bool { archive.detail?.myRole == .owner }
    /// 이름 · 테마 · 디자인을 바꿀 수 있는지
    var canEditLook: Bool { !archive.isReadOnly }
    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var originalTripId: Int64? { archive.detail?.linkedTripId }
    private var titleChanged: Bool { trimmedTitle != archive.title }
    private var themeChanged: Bool { theme != archive.theme }
    private var designChanged: Bool { theme.designKey(keeping: designKey) != archive.designKey }
    private var tripChanged: Bool { isOwner && tripId != originalTripId }

    var hasChanges: Bool {
        (canEditLook && (titleChanged || themeChanged || designChanged)) || tripChanged || pendingRepack != nil
    }

    var canSave: Bool { hasChanges && !trimmedTitle.isEmpty && !isSaving && !isDeleting }

    var selectedTrip: TripSummary? { trips.first { $0.tripId == tripId } }

    /// 고를 수 있는 일정인지 — 다른 아카이브에 연결된 일정은 못 골라요 (ADR-001)
    func isAvailable(_ trip: TripSummary) -> Bool {
        trip.linkedArchiveId == nil || trip.linkedArchiveId == archive.archiveId
    }

    func selectTheme(_ option: ArchiveTheme) {
        guard option != theme else { return }
        theme = option
        designKey = option.designKey(keeping: option == archive.theme ? archive.designKey : designKey)
        serverProblem = nil
    }

    // MARK: - 불러오기

    /// 연결할 일정 후보 — 최근 것부터 최대 100개 (만들기 화면과 같아요)
    func loadTrips() async {
        guard isOwner else { return }
        do {
            var all: [TripSummary] = []
            for page in 1...2 {
                let result = try await client.page(.trips(page: page, size: PageSize.max))
                all += result.items
                if !result.meta.hasNext { break }
            }
            trips = all
            tripsFailed = false
        } catch let error as APIError {
            if error.kind != .cancelled { tripsFailed = true }
        } catch {}
    }

    // MARK: - 저장

    /// 다 저장했으면 true
    func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        serverProblem = nil
        defer { isSaving = false }
        do {
            try await saveLook()
            if let pending = pendingRepack {
                archive.apply(try await client.data(.saveArchiveLayout(id: archive.archiveId, items: pending)))
                pendingRepack = nil
            }
            if tripChanged {
                let detail: ArchiveDetail = if let tripId {
                    try await client.data(.linkArchiveTrip(id: archive.archiveId, tripId: tripId))
                } else {
                    try await client.data(.unlinkArchiveTrip(id: archive.archiveId))
                }
                archive.apply(detail)
            }
            return true
        } catch let error as APIError {
            await handle(error)
            return false
        } catch {
            return false
        }
    }

    /// 이름 · 테마 · 디자인. 테마가 바뀌면 사진 자리도 새 테마에 맞춰 둬요
    private func saveLook() async throws {
        guard canEditLook, titleChanged || themeChanged || designChanged else { return }
        let key = theme.designKey(keeping: designKey)
        let body = ArchiveUpdateBody(title: titleChanged ? trimmedTitle : nil,
                                     theme: themeChanged ? theme : nil,
                                     designKey: (themeChanged || designChanged) ? key : nil)
        // 바꾸기 전 테마로 나눈 쪽 그대로 — 보던 순서
        let readingOrder = archive.pages.flatMap(\.items)
        archive.apply(try await client.data(.updateArchive(id: archive.archiveId, body)))
        title = archive.title
        // apply 뒤엔 themeChanged가 false라 보낸 값으로 봐요
        if body.theme != nil, !readingOrder.isEmpty {
            pendingRepack = ArchiveSlots.repacked(readingOrder, theme: archive.theme)
            archive.currentPage = 0
        }
    }

    private func handle(_ error: APIError) async {
        guard error.kind != .cancelled else { return }
        switch error.code {
        case .tripArchiveAlreadyLinked:
            serverProblem = ("이 일정엔 이미 다른 아카이브가 있어요.", "다른 일정을 골라 주세요.")
            tripId = originalTripId
            await loadTrips()
        case .tripNotFound:
            serverProblem = ("고른 일정을 찾을 수 없어요.", "지워진 일정이에요. 다른 일정을 골라 주세요.")
            tripId = originalTripId
            await loadTrips()
        case .collaborationClosed:
            serverProblem = ("공동 편집이 끝났어요.", "이름 · 테마는 더 바꿀 수 없어요.")
            await archive.load()
        default:
            if let reason = error.fieldErrors["title"] {
                titleProblem = reason
            } else if pendingRepack != nil {
                serverProblem = ("테마는 바꿨지만 사진 자리를 맞추지 못했어요.", "저장을 한 번 더 눌러 주세요.")
            } else {
                serverProblem = ("저장하지 못했어요.", error.userMessage)
            }
        }
    }

    // MARK: - 삭제

    /// 지웠으면 true
    func delete() async -> Bool {
        isDeleting = true
        defer { isDeleting = false }
        do {
            _ = try await client.data(.deleteArchive(id: archive.archiveId))
            return true
        } catch let error as APIError {
            if error.kind != .cancelled {
                serverProblem = ("아카이브를 삭제하지 못했어요.", error.userMessage)
            }
            return false
        } catch {
            return false
        }
    }
}
