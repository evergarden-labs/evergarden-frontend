//
//  ProfileEditModel.swift
//  evergarden
//
//  프로필 수정 상태 (MY-02) — 디자인 캔버스 'ProfileEdit'
//  - 닉네임: 한글·영문·숫자 1~20자, 중복 불가 (ADR-025 · ADR-053)
//    지금 쓰는 닉네임 그대로면 확인 없이 저장 가능. 바꿨으면 '중복 확인'을 통과해야 저장
//    (지금 내 닉네임으로 중복 확인을 부르면 '사용 중'이 와서, 같은 이름일 땐 부르지 않아요)
//  - 사진: 고르면 미리 보여 주고, 저장할 때 올려서 profileMediaId로 보내요 (ADR-068)
//    한 번 올린 사진은 기억해 두고, 닉네임 저장이 실패해 다시 눌러도 또 올리지 않아요
//  - 저장 때 409 NICKNAME_DUPLICATED → 다시 '사용 중' (중복 확인은 미리보기라서, ADR-069)
//
//  기본 이미지로 되돌리기는 서버에 방법이 없어요 (profileMediaId를 비우면 '안 바꿈')
//
import Observation
import PhotosUI
import SwiftUI
import UIKit

@Observable
final class ProfileEditModel {
    enum NicknameCheck: Equatable {
        /// 지금 쓰는 닉네임 그대로
        case unchanged
        /// 바꿨는데 아직 확인 안 함
        case needsCheck
        case checking
        case available
        case taken
    }

    let original: MyProfile
    var nickname: String {
        didSet {
            if nickname.count > NicknameRule.maxLength {
                nickname = String(nickname.prefix(NicknameRule.maxLength))
            }
            guard nickname != oldValue else { return }
            check = nickname == original.nickname ? .unchanged : .needsCheck
        }
    }
    private(set) var check: NicknameCheck = .unchanged
    /// 새로 고른 사진 (미리보기)
    private(set) var pickedImage: UIImage?
    private(set) var isLoadingPhoto = false
    private(set) var isSaving = false
    var transientMessage: String?

    @ObservationIgnored private var pickedFile: PreparedMedia?
    /// 이미 올린 사진의 mediaId (다시 저장할 때 또 올리지 않게)
    @ObservationIgnored private var uploadedMediaId: Int64?
    @ObservationIgnored private let workDir: URL
    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let storage: MediaStorageUploader

    init(profile: MyProfile, client: APIClient = .shared, storage: MediaStorageUploader = MediaStorageUploader()) {
        original = profile
        nickname = profile.nickname
        self.client = client
        self.storage = storage
        workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("profile-photo-\(UUID().uuidString)", isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: workDir)
    }

    // MARK: - 상태

    var isFormatValid: Bool { NicknameRule.isValid(nickname) }
    var nicknameChanged: Bool { nickname != original.nickname }
    var photoChanged: Bool { pickedFile != nil }

    var canCheck: Bool { isFormatValid && check == .needsCheck }

    /// 바뀐 게 있고, 닉네임은 그대로거나 확인을 통과했을 때
    var canSave: Bool {
        guard !isSaving, !isLoadingPhoto, nicknameChanged || photoChanged else { return false }
        return check == .unchanged || check == .available
    }

    // MARK: - 닉네임 중복 확인

    func checkNickname() async {
        guard canCheck else { return }
        let target = nickname
        check = .checking
        do {
            let result = try await client.data(.nicknameAvailability(target))
            // 확인하는 사이 글자를 바꿨으면 결과를 버려요
            guard nickname == target else { return }
            check = result.available ? .available : .taken
        } catch let error as APIError {
            guard nickname == target else { return }
            check = .needsCheck
            if error.kind != .cancelled { transientMessage = error.userMessage }
        } catch {
            if nickname == target { check = .needsCheck }
        }
    }

    // MARK: - 사진

    /// 사진 앱에서 받아 형식 · 크기를 맞추고 미리보기를 만들어요 (올리기는 저장할 때)
    func pick(_ item: PhotosPickerItem) async {
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }
        do {
            try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
            guard let picked = try await item.loadTransferable(type: PickedImage.self) else {
                throw MediaPrepareProblem.unreadable
            }
            let target = workDir.appendingPathComponent("\(UUID().uuidString)-\(picked.url.lastPathComponent)")
            try FileManager.default.moveItem(at: picked.url, to: target)
            let prepared = try MediaPreparer.prepareImage(target, dir: workDir, index: 0)
            guard let preview = Self.thumbnail(prepared.fileURL) else { throw MediaPrepareProblem.unreadable }
            pickedFile = prepared
            pickedImage = preview
            uploadedMediaId = nil
        } catch let problem as MediaPrepareProblem {
            transientMessage = problem.message
        } catch {
            transientMessage = MediaPrepareProblem.unreadable.message
        }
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

    // MARK: - 저장

    /// 성공하면 새 프로필을 돌려줘요
    func save() async -> MyProfile? {
        guard canSave else { return nil }
        isSaving = true
        defer { isSaving = false }
        do {
            var body = ProfileUpdateBody()
            if nicknameChanged { body.nickname = nickname }
            if let pickedFile { body.profileMediaId = try await upload(pickedFile) }
            return try await client.data(.updateMyProfile(body))
        } catch let error as APIError {
            switch error.code {
            case .nicknameDuplicated?:
                // 확인과 저장 사이에 다른 사람이 먼저 가져갔어요
                check = .taken
            case .mediaNotFound?, .notResourceOwner?, .invalidMediaFormat?:
                // 올린 사진을 서버가 못 쓰면 다음엔 새로 올려요
                uploadedMediaId = nil
                transientMessage = "사진을 저장하지 못했어요. 다른 사진으로 다시 시도해 주세요."
            default:
                if let reason = error.fieldErrors["nickname"] {
                    transientMessage = reason
                } else if error.kind != .cancelled {
                    transientMessage = error.userMessage
                }
            }
        } catch let message as UploadFailure {
            transientMessage = message.text
        } catch {
            transientMessage = "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
        }
        return nil
    }

    private struct UploadFailure: Error {
        let text: String
    }

    /// 올릴 주소 받기 → 스토리지에 PUT → 끝 알리기. mediaId를 돌려줘요
    private func upload(_ media: PreparedMedia) async throws -> Int64 {
        if let uploadedMediaId { return uploadedMediaId }
        let tickets = try await client.data(.mediaUploadURLs([media.file]))
        guard let ticket = tickets.first else { throw APIError.invalidResponse(status: 200) }
        guard await storage.put(media, to: ticket.uploadUrl, onProgress: { _ in }) else {
            throw UploadFailure(text: "사진을 올리지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.")
        }
        let done = try await client.data(.completeMedia([ticket.mediaId]))
        guard done.contains(where: { $0.mediaId == ticket.mediaId && $0.status == .ready }) else {
            throw UploadFailure(text: "사진을 올리지 못했어요. 잠시 후 다시 시도해 주세요.")
        }
        uploadedMediaId = ticket.mediaId
        return ticket.mediaId
    }
}
