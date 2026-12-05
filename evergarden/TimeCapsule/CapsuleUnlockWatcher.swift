//
//  CapsuleUnlockWatcher.swift
//  evergarden
//
//  앱을 켤 때 · 다시 앞으로 올 때 위치 캡슐이 열렸는지 봐요 (TC-04 · ADR-026)
//  - 백그라운드 위치는 쓰지 않아요. 앱을 연 그 자리에서 한 번만 확인해요
//  - 봉인 중인 위치 캡슐이 있을 때만, 위치 권한을 이미 받았을 때만 (켜자마자 권한을 묻지 않아요)
//  - 너무 자주 묻지 않게 5분에 한 번까지
//  - 새로 열린 캡슐이 있으면 서버가 CAPSULE_UNLOCK 알림을 만들어요
//  알림 · 토스트에서 캡슐로 갈 때 `pendingCapsuleId`를 거쳐 타임캡슐 탭이 그 상세를 열어요
//
import CoreLocation
import Foundation
import Observation

@Observable
final class CapsuleUnlockWatcher {
    /// 타임캡슐 탭이 열어 줄 캡슐. 열고 나면 nil로
    var pendingCapsuleId: Int64?
    /// 확인해서 새로 열린 캡슐이 있을 때마다 올라가요 — 목록이 보고 다시 불러와요
    private(set) var revision = 0

    @ObservationIgnored private var lastCheck: Date?
    @ObservationIgnored private var checking = false
    @ObservationIgnored private let location = CurrentLocation()
    @ObservationIgnored private let client: APIClient

    static let minInterval: TimeInterval = 5 * 60
    private static let maxPages = 5

    init(client: APIClient = .shared) {
        self.client = client
    }

    /// 새로 열 수 있게 된 캡슐 (없거나 확인을 건너뛰면 빈 배열)
    func checkNearby(now: Date = Date()) async -> [TimeCapsuleSummary] {
        guard !checking else { return [] }
        if let lastCheck, now.timeIntervalSince(lastCheck) < Self.minInterval { return [] }
        // 켜자마자 권한 창을 띄우지 않아요. 허용해 둔 사람만
        switch CLLocationManager().authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: break
        default: return []
        }
        checking = true
        defer { checking = false }
        lastCheck = now

        do {
            guard try await hasSealedLocationCapsule() else { return [] }
            let here = try await location.fetch()
            let unlocked = try await client.data(.checkCapsuleUnlock(lat: here.coordinate.latitude,
                                                                     lng: here.coordinate.longitude))
            if !unlocked.isEmpty { revision += 1 }
            return unlocked
        } catch {
            // 조용히 넘어가요. 다음에 앱을 열 때 다시 봐요
            lastCheck = nil
            return []
        }
    }

    private func hasSealedLocationCapsule() async throws -> Bool {
        var cursor: String?
        for _ in 0..<Self.maxPages {
            let page = try await client.cursorPage(.timeCapsules(cursor: cursor))
            if page.items.contains(where: { $0.unlockType == .location && $0.status == .sealed }) { return true }
            guard page.meta.hasNext, let next = page.meta.nextCursor else { return false }
            cursor = next
        }
        return false
    }
}
