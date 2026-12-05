//
//  CurrentLocation.swift
//  evergarden
//
//  지역 인증에 쓸 현재 위치를 한 번 받아요 (MAP-01)
//  - 처음이면 '앱 사용 중 허용' 권한을 물어요 (Info.plist NSLocationWhenInUseUsageDescription)
//  - 거절 · 제한이면 `.denied` — 설정 앱으로 안내해요
//  - 정확도는 서버가 다시 봐요(100m — ADR-016). 앱은 받은 그대로 보내요
//
import CoreLocation

@MainActor
final class CurrentLocation: NSObject, CLLocationManagerDelegate {
    enum Failure: Error {
        /// 권한 거절 · 제한 · 기기 위치 서비스 꺼짐
        case denied
        /// 위치를 못 잡았어요 (실내 · 신호 약함 등)
        case unavailable
    }

    private let manager = CLLocationManager()
    private var authorizationWaiters: [CheckedContinuation<Void, Never>] = []
    private var locationWaiter: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    /// 권한을 확인(필요하면 묻고)한 뒤 위치 하나를 받아요
    func fetch() async throws(Failure) -> CLLocation {
        if manager.authorizationStatus == .notDetermined {
            await withCheckedContinuation { continuation in
                authorizationWaiters.append(continuation)
                manager.requestWhenInUseAuthorization()
            }
        }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: break
        default: throw .denied
        }

        // 이미 받는 중이면 그 결과를 기다리지 않고 새로 받아요 (이전 요청은 실패로 끝내요)
        locationWaiter?.resume(throwing: Failure.unavailable)
        do {
            return try await withCheckedThrowingContinuation { continuation in
                locationWaiter = continuation
                manager.requestLocation()
            }
        } catch let failure as Failure {
            throw failure
        } catch {
            throw .unavailable
        }
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            guard status != .notDetermined else { return }
            let waiters = authorizationWaiters
            authorizationWaiters = []
            waiters.forEach { $0.resume() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        MainActor.assumeIsolated {
            locationWaiter?.resume(returning: location)
            locationWaiter = nil
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let denied = (error as? CLError)?.code == .denied
        MainActor.assumeIsolated {
            locationWaiter?.resume(throwing: denied ? Failure.denied : Failure.unavailable)
            locationWaiter = nil
        }
    }
}
