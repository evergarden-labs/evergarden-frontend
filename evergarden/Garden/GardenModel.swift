//
//  GardenModel.swift
//  evergarden
//
//  정원 화면 상태 (GARDEN-01)
//  - 정원 탭에 들어올 때마다 새로 받아요 (지역 인증으로 식물이 바뀌었을 수 있어서)
//  - 이미 받은 게 있으면 다시 받는 동안에도 그대로 보여 줘요
//  - 식물 하나를 누르면 골라 두고, 다시 누르면 풀어요
//
import Foundation
import Observation

@Observable
final class GardenModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var garden: Garden?
    private(set) var error: APIError?
    /// 고른 식물 (정보 카드)
    var selectedId: Int64?

    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    var objects: [UserGardenObject] { garden?.objects ?? [] }
    var isEmpty: Bool { objects.isEmpty }

    var selected: UserGardenObject? {
        guard let selectedId else { return nil }
        return objects.first { $0.id == selectedId }
    }

    /// 자리 번호 (1부터, 해금 순서)
    func slotNumber(of object: UserGardenObject) -> Int? {
        objects.firstIndex { $0.id == object.id }.map { $0 + 1 }
    }

    func toggle(_ object: UserGardenObject) {
        selectedId = selectedId == object.id ? nil : object.id
    }

    func load() async {
        if garden == nil { phase = .loading }
        do {
            garden = try await client.data(.garden())
            error = nil
            phase = .loaded
            // 고른 식물이 사라졌으면 풀어요
            if let selectedId, !objects.contains(where: { $0.id == selectedId }) { self.selectedId = nil }
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            // 이미 보여 주던 정원이 있으면 그대로 둬요
            if garden == nil {
                self.error = error
                phase = .failed
            }
        } catch {}
    }
}
