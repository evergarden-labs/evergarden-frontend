//
//  ProfileEditModel.swift
//  evergarden
//
//  프로필 수정 상태 (MY-02) — 디자인 캔버스 'ProfileEdit'
//  - 닉네임: 한글·영문·숫자 1~20자, 중복 불가 (ADR-025 · ADR-053)
//    지금 쓰는 닉네임 그대로면 확인 없이 저장 가능. 바꿨으면 '중복 확인'을 통과해야 저장
//    (지금 내 닉네임으로 중복 확인을 부르면 '사용 중'이 와서, 같은 이름일 땐 부르지 않아요)
//  - 사진: 고르면 미리 보여 주고, 저장할 때 올려서 profileMediaId로 보내요 (ADR-068 · ProfilePhotoDraft)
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
    let photo: ProfilePhotoDraft
    private(set) var isSaving = false
    var transientMessage: String?

    @ObservationIgnored private let client: APIClient

    init(profile: MyProfile, client: APIClient = .shared, photo: ProfilePhotoDraft = ProfilePhotoDraft()) {
        original = profile
        nickname = profile.nickname
        self.client = client
        self.photo = photo
    }

    /// 새로 고른 사진 (미리보기)
    var pickedImage: UIImage? { photo.image }
    var isLoadingPhoto: Bool { photo.isLoading }

    // MARK: - 상태

    var isFormatValid: Bool { NicknameRule.isValid(nickname) }
    var nicknameChanged: Bool { nickname != original.nickname }
    var photoChanged: Bool { photo.hasPhoto }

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
        do {
            try await photo.pick(item)
        } catch {
            transientMessage = error.message
        }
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
            body.profileMediaId = try await photo.upload()
            return try await client.data(.updateMyProfile(body))
        } catch let error as APIError {
            switch error.code {
            case .nicknameDuplicated?:
                // 확인과 저장 사이에 다른 사람이 먼저 가져갔어요
                check = .taken
            case .mediaNotFound?, .notResourceOwner?, .invalidMediaFormat?:
                // 올린 사진을 서버가 못 쓰면 다음엔 새로 올려요
                photo.forgetUpload()
                transientMessage = "사진을 저장하지 못했어요. 다른 사진으로 다시 시도해 주세요."
            default:
                if let reason = error.fieldErrors["nickname"] {
                    transientMessage = reason
                } else if error.kind != .cancelled {
                    transientMessage = error.userMessage
                }
            }
        } catch let failure as ProfilePhotoDraft.Failure {
            transientMessage = failure.message
        } catch {
            transientMessage = "잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요."
        }
        return nil
    }
}
