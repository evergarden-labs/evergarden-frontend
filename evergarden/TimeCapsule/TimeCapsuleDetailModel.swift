//
//  TimeCapsuleDetailModel.swift
//  evergarden
//
//  타임캡슐 상세 상태 (TC-03 · TC-05 · TC-06 · TC-07)
//  - GET /time-capsules/{id}: 봉인 · 열 수 있음이면 조건만, 열어봄이면 글 · 사진까지
//  - 열기: POST /{id}/open 을 보내는 동안 여는 연출(최소 2.4초)을 보여 줘요
//    · CAPSULE_ALREADY_OPENED → 조용히 다시 받아 열어본 화면으로
//    · CAPSULE_NOT_UNLOCKABLE → 연출 없이 안내 (위치 캡슐이면 거리 안내)
//  - 위치 캡슐: '위치 확인하기' → 현재 위치로 POST /unlock-check (ADR-026)
//    이 캡슐이 열 수 있게 되면 다시 받고, 아니면 장소까지 거리를 알려 줘요
//  - 삭제: DELETE /{id} — 실제로 지워져요
//
import CoreLocation
import Foundation
import Observation

@Observable
final class TimeCapsuleDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 위치 확인 결과
    enum LocationCheck: Equatable {
        /// 아직 안 해 봤어요
        case idle
        case checking
        /// 장소에서 이만큼 떨어져 있어요 (반경 밖)
        case tooFar(meters: Double)
        /// 위치 권한이 꺼져 있어요
        case denied
        /// 위치를 못 잡았어요
        case unavailable
    }

    let capsuleId: Int64
    private(set) var phase: Phase = .loading
    private(set) var error: APIError?
    private(set) var detail: TimeCapsuleDetail?
    /// 여는 연출 중
    private(set) var isOpening = false
    private(set) var isDeleting = false
    private(set) var locationCheck: LocationCheck = .idle
    /// 짧게 알릴 문장 (토스트)
    var notice: String?

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private lazy var location = CurrentLocation()
    /// 여는 연출을 최소 이만큼 보여 줘요
    private static let openingDuration: Duration = .milliseconds(2400)

    init(capsuleId: Int64, client: APIClient = .shared) {
        self.capsuleId = capsuleId
        self.client = client
    }

    func load() async {
        if detail == nil { phase = .loading }
        do {
            detail = try await client.data(.timeCapsule(id: capsuleId))
            error = nil
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if detail == nil {
                self.error = error
                phase = .failed
            } else {
                notice = error.userMessage
            }
        } catch {}
    }

    /// 열기 — 성공하면 true (목록을 새로 받게)
    func open() async -> Bool {
        guard !isOpening, detail?.status == .unlockable else { return false }
        isOpening = true
        defer { isOpening = false }
        let started = ContinuousClock.now
        do {
            let opened = try await client.data(.openTimeCapsule(id: capsuleId))
            // 연출을 끝까지 보여 줘요
            let elapsed = ContinuousClock.now - started
            if elapsed < Self.openingDuration {
                try? await Task.sleep(for: Self.openingDuration - elapsed)
            }
            detail = opened
            return true
        } catch let error as APIError {
            switch error.code {
            case .capsuleAlreadyOpened:
                await load()
                return true
            case .capsuleNotUnlockable:
                await load()
                notice = detail?.unlockType == .location
                    ? "지금은 열 수 없어요. 그 장소에 가서 위치를 다시 확인해 주세요."
                    : "아직 열 수 없어요. 열리는 날까지 기다려 주세요."
                return false
            default:
                if error.kind != .cancelled { notice = error.userMessage }
                return false
            }
        } catch {
            return false
        }
    }

    /// 위치 캡슐 — 지금 위치로 열 수 있는지 확인해요
    func checkLocation() async {
        guard let detail, detail.unlockType == .location, locationCheck != .checking else { return }
        locationCheck = .checking
        let here: CLLocation
        do {
            here = try await location.fetch()
        } catch .denied {
            locationCheck = .denied
            return
        } catch {
            locationCheck = .unavailable
            return
        }
        do {
            let unlocked = try await client.data(.checkCapsuleUnlock(lat: here.coordinate.latitude,
                                                                     lng: here.coordinate.longitude))
            if unlocked.contains(where: { $0.capsuleId == capsuleId }) {
                locationCheck = .idle
                await load()
                return
            }
            // 이미 열 수 있게 된 뒤였을 수도 있어요 (다른 화면에서 확인)
            await load()
            if self.detail?.status != .sealed {
                locationCheck = .idle
                return
            }
            let condition = detail.unlockCondition
            if let lat = condition.lat, let lng = condition.lng {
                locationCheck = .tooFar(meters: here.distance(from: CLLocation(latitude: lat, longitude: lng)))
            } else {
                locationCheck = .unavailable
            }
        } catch let error as APIError {
            locationCheck = .idle
            if error.kind != .cancelled { notice = error.userMessage }
        } catch {
            locationCheck = .idle
        }
    }

    /// 삭제 — 성공하면 true
    func delete() async -> Bool {
        guard !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }
        do {
            _ = try await client.data(.deleteTimeCapsule(id: capsuleId))
            return true
        } catch let error as APIError {
            // 이미 지워졌으면 지운 것과 같아요
            if error.code == .timeCapsuleNotFound { return true }
            if error.kind != .cancelled { notice = error.userMessage }
            return false
        } catch {
            return false
        }
    }
}
