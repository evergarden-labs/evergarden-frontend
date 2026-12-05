//
//  GardenCollectionModel.swift
//  evergarden
//
//  정원 도감 상태 (GARDEN-01)
//  - 도감 전체(GET /garden-objects)와 내 정원(GET /garden)을 같이 받아 id로 합쳐요
//  - 해금한 건 해금 순서대로 앞에, 아직인 건 뒤에 (서버 id 순)
//  - 지역 칩으로 거를 수 있어요 (nil = 전체)
//
import Foundation
import Observation

@Observable
final class GardenCollectionModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 도감 한 칸
    struct Entry: Identifiable {
        let plant: GardenObject
        /// 해금했으면 내 식물, 아직이면 nil
        let owned: UserGardenObject?

        var id: Int64 { plant.id }
    }

    private(set) var phase: Phase = .loading
    private(set) var entries: [Entry] = []
    private(set) var error: APIError?
    /// 고른 지역 코드 (nil = 전체)
    var filter: String?

    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    var unlockedCount: Int { entries.filter { $0.owned != nil }.count }

    /// 칩에 놓을 지역 (도감 순서, 겹치지 않게)
    var regions: [RegionSummary] {
        var seen = Set<String>()
        return entries.compactMap(\.plant.region).filter { seen.insert($0.code).inserted }
    }

    var shown: [Entry] {
        guard let filter else { return entries }
        return entries.filter { $0.plant.region?.code == filter }
    }

    func load() async {
        if entries.isEmpty { phase = .loading }
        do {
            async let all = client.data(.gardenObjects())
            async let mine = client.data(.garden())
            let (plants, garden) = try await (all, mine)
            let owned = Dictionary(garden.objects.map { ($0.gardenObject.id, $0) }, uniquingKeysWith: { first, _ in first })
            let unlocked = garden.objects.compactMap { object in
                plants.first { $0.id == object.gardenObject.id }.map { Entry(plant: $0, owned: object) }
            }
            let locked = plants.filter { owned[$0.id] == nil }.map { Entry(plant: $0, owned: nil) }
            entries = unlocked + locked
            error = nil
            phase = .loaded
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            if entries.isEmpty {
                self.error = error
                phase = .failed
            }
        } catch {}
    }
}
