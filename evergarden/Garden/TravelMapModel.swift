//
//  TravelMapModel.swift
//  evergarden
//
//  여행 지도 상태 (MAP-01 · 02 · 03)
//  - 16개 시/도 방문 현황을 받아 칸을 칠해요
//  - 칸을 고르면 그 지역 관광지 몇 곳을 보여 줘요
//  - '여기서 방문 인증': 현재 위치 → POST /region-visits → 결과 카드
//    판정은 서버가 좌표로 해요. 고른 칸과 다른 곳에서 인증되면 그 지역으로 옮겨 가요
//
import CoreLocation
import Foundation
import Observation

@Observable
final class TravelMapModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 인증 결과 카드에 보여 줄 것
    enum Outcome {
        case reward(RegionVisitResult)
        /// 정확도가 100m보다 넓어요 (실내 · 지하 · '정확한 위치' 꺼짐)
        case lowAccuracy
        /// 위치 권한이 없어요 → 설정 열기
        case permissionDenied
        /// 위치를 못 잡았어요
        case locationUnavailable
        /// 좌표 근처에서 지역을 판정하지 못했어요
        case regionNotDetermined
        /// 그 밖의 오류 (관광공사 장애 · 네트워크 등)
        case failed(APIError)

        var isSuccess: Bool {
            if case .reward = self { return true }
            return false
        }
    }

    enum Verify {
        case idle
        case verifying
        case done(Outcome)
    }

    private(set) var phase: Phase = .loading
    private(set) var statuses: [RegionVisitStatus] = []
    private(set) var error: APIError?
    private(set) var selectedCode: String?
    private(set) var verify: Verify = .idle
    /// 정원에 식물이 생기거나 자랐거나 쉬는 중이면 보상 화면으로 크게 보여 줘요 (닫으면 nil)
    var presentedReward: RegionVisitResult?
    /// 지역별 둘러보기 장소 (한 번 받은 건 다시 안 받아요)
    private(set) var places: [String: [PlaceSummary]] = [:]
    private(set) var loadingPlaces: Set<String> = []

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let location = CurrentLocation()

    /// 지도에 놓을 순서 (대략 실제 위치 — 디자인 캔버스 '여행 지도')
    static let layout = ["인천", "서울", "경기", "강원",
                         "충남", "세종", "충북", "경북",
                         "전북", "대전", "대구", "울산",
                         "전남광주", "제주", "경남", "부산"]

    /// 서버 정확도 기준 (ADR-016)
    static let accuracyLimit: CLLocationAccuracy = 100
    /// 둘러보기는 관광지에서 몇 곳만
    private static let placeType = "12"
    private static let placeCount = 3

    init(client: APIClient = .shared) {
        self.client = client
    }

    // MARK: - 읽기

    /// 지도 칸 이름(줄임말) → 상태
    func status(forTile name: String) -> RegionVisitStatus? {
        statuses.first { RegionCatalog.shortName($0.region.name) == name }
    }

    var selected: RegionVisitStatus? {
        guard let selectedCode else { return nil }
        return statuses.first { $0.region.code == selectedCode }
    }

    var visitedCount: Int { statuses.filter(\.visited).count }

    var isVerifying: Bool {
        if case .verifying = verify { return true }
        return false
    }

    /// 시군구 코드는 시/도 코드로 시작해요(콘텐츠랩 코드 — ADR-004). 세종은 시/도 자체가 5자리
    func sidoCode(of region: RegionSummary) -> String? {
        statuses.map(\.region.code)
            .filter { region.code.hasPrefix($0) }
            .max { $0.count < $1.count }
    }

    // MARK: - 불러오기

    func load() async {
        if statuses.isEmpty { phase = .loading }
        do {
            statuses = try await client.data(.myRegions())
            error = nil
            phase = .loaded
            if selectedCode == nil || selected == nil {
                // 마지막으로 다녀온 곳, 없으면 서울
                let recent = statuses.filter { $0.lastVisitedAt != nil }.max { $0.lastVisitedAt! < $1.lastVisitedAt! }
                select(recent?.region.code ?? status(forTile: "서울")?.region.code ?? statuses.first?.region.code)
            }
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if statuses.isEmpty {
                self.error = error
                phase = .failed
            }
        } catch {}
    }

    func select(_ code: String?) {
        guard !isVerifying else { return }
        selectedCode = code
        verify = .idle
        if let code { Task { await loadPlaces(code) } }
    }

    private func loadPlaces(_ code: String) async {
        guard places[code] == nil, !loadingPlaces.contains(code) else { return }
        loadingPlaces.insert(code)
        defer { loadingPlaces.remove(code) }
        // 실패하면 둘러보기만 비워 둬요 (다시 고르면 또 받아요)
        if let page = try? await client.page(.regionPlaces(code: code, contentTypeId: Self.placeType, size: Self.placeCount)) {
            places[code] = page.items
        }
    }

    // MARK: - 인증

    func verifyHere() async {
        guard !isVerifying else { return }
        verify = .verifying
        let outcome = await runVerify()
        verify = .done(outcome)
        if case .reward(let result) = outcome, result.reward?.gardenObject != nil {
            presentedReward = result
        }
    }

    private func runVerify() async -> Outcome {
        let here: CLLocation
        do {
            here = try await location.fetch()
        } catch .denied {
            return .permissionDenied
        } catch {
            return .locationUnavailable
        }
        // 서버도 거절하지만, 미리 알 수 있으면 요청하지 않아요
        guard here.horizontalAccuracy >= 0, here.horizontalAccuracy <= Self.accuracyLimit else { return .lowAccuracy }

        let body = RegionVisitBody(lat: here.coordinate.latitude,
                                   lng: here.coordinate.longitude,
                                   accuracyMeters: here.horizontalAccuracy,
                                   regionCode: nil)
        do {
            let result = try await client.data(.verifyRegionVisit(body))
            await load()
            // 실제로 인증된 지역으로 옮겨요 (결과 카드는 그대로)
            if let sido = sidoCode(of: result.region), sido != selectedCode {
                selectedCode = sido
                Task { await loadPlaces(sido) }
            }
            return .reward(result)
        } catch let error as APIError {
            switch error.code {
            case .locationAccuracyTooLow: return .lowAccuracy
            case .regionNotDetermined, .locationMismatch: return .regionNotDetermined
            default: return .failed(error)
            }
        } catch {
            return .locationUnavailable
        }
    }

    /// 결과를 닫고 다시 '여기서 방문 인증'으로
    func resetVerify() {
        guard !isVerifying else { return }
        verify = .idle
    }
}
