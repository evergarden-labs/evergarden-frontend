//
//  ProfilePhotoDraft.swift
//  evergarden
//
//  새로 고른 프로필 사진 (ADR-068) — 프로필 수정(MY-02) · 온보딩(ONB-01)이 같이 써요
//  - 고르면 형식 · 크기를 맞추고 미리보기를 만들어요 (올리기는 저장할 때)
//  - 올리기: 올릴 주소 받기 → 스토리지에 PUT → 끝 알리기 → mediaId
//    한 번 올린 사진은 기억해 두고, 저장이 실패해 다시 눌러도 또 올리지 않아요
//
import Observation
import PhotosUI
import SwiftUI
import UIKit

@Observable
final class ProfilePhotoDraft {
    /// 새로 고른 사진 (미리보기)
    private(set) var image: UIImage?
    private(set) var isLoading = false

    @ObservationIgnored private var file: PreparedMedia?
    /// 이미 올린 사진의 mediaId (다시 저장할 때 또 올리지 않게)
    @ObservationIgnored private var uploadedMediaId: Int64?
    @ObservationIgnored private let workDir: URL
    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let storage: MediaStorageUploader

    struct Failure: Error {
        let message: String
    }

    init(client: APIClient = .shared, storage: MediaStorageUploader = MediaStorageUploader()) {
        self.client = client
        self.storage = storage
        workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("profile-photo-\(UUID().uuidString)", isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: workDir)
    }

    /// 사진을 골랐는지
    var hasPhoto: Bool { file != nil }

    /// 사진 앱에서 받아 형식 · 크기를 맞추고 미리보기를 만들어요. 못 쓰는 사진이면 안내 문구를 던져요
    func pick(_ item: PhotosPickerItem) async throws(Failure) {
        isLoading = true
        defer { isLoading = false }
        do {
            try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
            guard let picked = try await item.loadTransferable(type: PickedImage.self) else {
                throw MediaPrepareProblem.unreadable
            }
            let target = workDir.appendingPathComponent("\(UUID().uuidString)-\(picked.url.lastPathComponent)")
            try FileManager.default.moveItem(at: picked.url, to: target)
            let prepared = try MediaPreparer.prepareImage(target, dir: workDir, index: 0)
            guard let preview = Self.thumbnail(prepared.fileURL) else { throw MediaPrepareProblem.unreadable }
            file = prepared
            image = preview
            uploadedMediaId = nil
        } catch let problem as MediaPrepareProblem {
            throw Failure(message: problem.message)
        } catch {
            throw Failure(message: MediaPrepareProblem.unreadable.message)
        }
    }

    /// 서버가 올린 사진을 못 쓴다고 했을 때 — 다음엔 새로 올려요
    func forgetUpload() {
        uploadedMediaId = nil
    }

    /// 고른 사진을 올리고 mediaId를 돌려줘요. 고른 게 없으면 nil
    /// API 오류는 `APIError`로, 스토리지 · 완료 확인 실패는 `Failure`로 던져요
    func upload() async throws -> Int64? {
        guard let file else { return nil }
        if let uploadedMediaId { return uploadedMediaId }
        let tickets = try await client.data(.mediaUploadURLs([file.file]))
        guard let ticket = tickets.first else { throw APIError.invalidResponse(status: 200) }
        guard await storage.put(file, to: ticket.uploadUrl, onProgress: { _ in }) else {
            throw Failure(message: "사진을 올리지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.")
        }
        let done = try await client.data(.completeMedia([ticket.mediaId]))
        guard done.contains(where: { $0.mediaId == ticket.mediaId && $0.status == .ready }) else {
            throw Failure(message: "사진을 올리지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
        uploadedMediaId = ticket.mediaId
        return ticket.mediaId
    }

    /// 화면에 보일 작은 그림 (방향 반영)
    private static func thumbnail(_ url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 600,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
