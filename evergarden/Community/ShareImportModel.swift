//
//  ShareImportModel.swift
//  evergarden
//
//  게시물에 공유된 코스 · 아카이브 가져오기 (PLAN-12 · ARCH-16)
//  - 코스: 시작일만 고르면 원본 일수만큼 내 일정이 생겨요 (장소 · 순서 · 메모 복사, 원본은 그대로)
//  - 아카이브: 이름만 정하면 테마 · 배치 · 스티커(틀)만 복사돼요. 사진 · 영상은 빠져요
//  - 가져오면 플래너 · 아카이브 목록이 새로 받도록 알려요
//
import Foundation
import Observation

extension Notification.Name {
    /// 다른 화면에서 내 일정이 생겼어요 (커뮤니티에서 가져오기 등) — 플래너 목록이 새로 받아요
    static let egTripsChanged = Notification.Name("egTripsChanged")
    /// 다른 화면에서 내 아카이브가 생겼어요 — 아카이브 목록이 새로 받아요
    static let egArchivesChanged = Notification.Name("egArchivesChanged")
}

@Observable
final class ShareImportModel {
    let postId: Int64
    private(set) var isWorking = false
    /// 시트 안에 보여 줄 실패 안내
    private(set) var problem: String?
    /// 원본이나 게시물이 그 사이 지워졌어요 — 상세를 새로 받아 '삭제된 …' 카드로 바꿔요
    private(set) var sourceGone = false

    static let maxTitleLength = 60

    @ObservationIgnored private let client: APIClient

    init(postId: Int64, client: APIClient = .shared) {
        self.postId = postId
        self.client = client
    }

    /// 시작일에서 원본 일수만큼 — 시트에 '12.19 – 12.20'처럼 미리 보여 줘요
    static func endDate(start: DateOnly, courseStart: DateOnly, courseEnd: DateOnly) -> DateOnly {
        let days = max(0, courseStart.days(until: courseEnd))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = APIDateCoding.timeZone
        let end = calendar.date(byAdding: .day, value: days, to: start.startOfDay()) ?? start.startOfDay()
        return DateOnly(end)
    }

    func importCourse(start: DateOnly) async -> TripDetail? {
        guard !isWorking else { return nil }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            let trip = try await client.data(.importCourse(postId: postId, CourseImportBody(startDate: start, title: nil)))
            NotificationCenter.default.post(name: .egTripsChanged, object: nil)
            return trip
        } catch let error as APIError {
            handle(error, gone: "작성자가 원본 일정을 지워서 가져올 수 없어요.")
            return nil
        } catch {
            problem = "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
            return nil
        }
    }

    func importArchive(title: String) async -> ArchiveDetail? {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isWorking, !name.isEmpty, name.count <= Self.maxTitleLength else { return nil }
        isWorking = true
        problem = nil
        defer { isWorking = false }
        do {
            let archive = try await client.data(.importArchive(postId: postId, ArchiveImportBody(title: name)))
            NotificationCenter.default.post(name: .egArchivesChanged, object: nil)
            return archive
        } catch let error as APIError {
            handle(error, gone: "작성자가 원본 아카이브를 지워서 틀을 가져올 수 없어요.")
            return nil
        } catch {
            problem = "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
            return nil
        }
    }

    private func handle(_ error: APIError, gone: String) {
        guard error.kind != .cancelled else { return }
        switch error.code {
        case .postNotFound:
            problem = "게시물이 지워져서 가져올 수 없어요."
            sourceGone = true
        case .tripNotFound, .archiveNotFound:
            problem = gone
            sourceGone = true
        default:
            if let reason = error.fieldErrors["title"] {
                problem = reason
            } else {
                problem = error.userMessage
            }
        }
    }
}
