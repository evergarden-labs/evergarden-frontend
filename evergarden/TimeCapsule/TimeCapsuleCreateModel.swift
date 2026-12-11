//
//  TimeCapsuleCreateModel.swift
//  evergarden
//
//  타임캡슐 만들기 상태 (TC-01) — 디자인 캔버스 '타임캡슐 만들기'
//  - 제목(60자) · 누구에게(나 / 다른 사람 한 명 — 닉네임이 정확히 같은 사람을 찾아요) · 담을 사진(최대 20장) · 편지(5000자)
//  - 언제 열릴까요? 날짜(오늘보다 뒤) 또는 장소(반경 100m · 300m · 1km) — 하나만
//  - '봉인하고 묻기': 사진을 먼저 올리고(아카이브와 같은 방법) → POST /time-capsules
//  사진은 봉인할 때 올려요. 고르기만 하고 나가면 서버에 아무것도 남지 않아요
//
import CoreGraphics
import Foundation
import ImageIO
import Observation
import PhotosUI
import SwiftUI

/// 받은 · 열어본 캡슐에서 '답장 캡슐 묻기'로 올 때 — 제목과 받는 사람(나에게 쓴 캡슐이면 nil)을 미리 채워요
nonisolated struct CapsuleReply: Hashable, Sendable {
    let title: String
    let to: PostAuthor?
}

/// 열리는 장소
nonisolated struct CapsulePlace: Equatable, Sendable {
    var lat: Double
    var lng: Double
    /// 알아볼 수 있는 이름 (60자까지, 없으면 nil)
    var name: String?
}

@Observable
final class TimeCapsuleCreateModel {
    static let titleLimit = 60
    static let contentLimit = 5000
    static let photoLimit = MediaLimit.batch
    static let radii = [100, 300, 1000]

    var title = ""
    var content = ""
    /// 고른 순서 그대로
    var photos: [PhotosPickerItem] = [] {
        didSet { Task { await loadPreviews() } }
    }
    var unlockType: CapsuleUnlockType = .date
    /// 기본은 1년 뒤
    /// 기본은 고를 수 있는 가장 가까운 날(내일) — 오늘은 서버가 받지 않아요
    var unlockDate: Date = Calendar.current.date(byAdding: .day, value: 1, to: DateOnly.today.startOfDay()) ?? Date()
    var place: CapsulePlace?
    var radius = 300

    /// '다른 사람에게'를 골랐는지 (아니면 나에게)
    var sendsToOther = false
    /// 고른 받는 사람 — '다른 사람에게'인데 nil이면 아직 안 고른 것
    var recipient: PostAuthor?
    /// 받는 사람 찾기 — 닉네임이 정확히 같은 사람만 나와요 (GET /users/search)
    var recipientQuery = ""
    private(set) var searchResults: [PublicProfile] = []
    /// 마지막으로 찾아본 닉네임 (못 찾았을 때 안내용)
    private(set) var searchedNickname: String?
    private(set) var isSearching = false
    /// 내 id — 검색 결과에서 나를 고르지 않게 (화면이 프로필에서 넣어 줘요)
    var myUserId: Int64?

    /// 고른 사진 미리보기 (작게 줄인 것)
    private(set) var previews: [PhotosPickerItem: UIImage] = [:]
    private(set) var isSubmitting = false
    /// 봉인 버튼을 한 번 눌렀으면 빈칸을 빨갛게
    private(set) var triedSubmit = false
    /// 서버가 돌려준 칸별 오류
    private(set) var serverFieldErrors: [String: String] = [:]
    /// 짧게 알릴 문장 (토스트)
    var notice: String?

    /// 사진 올리기 진행
    let upload = ArchiveMediaUpload()
    @ObservationIgnored private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    // MARK: - 확인

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedContent: String { content.trimmingCharacters(in: .whitespacesAndNewlines) }
    var trimmedRecipientQuery: String { recipientQuery.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 실제로 다른 사람에게 보내는지
    var isToOther: Bool { sendsToOther && recipient != nil }

    /// 편지 칸 이름 — "미래의 나에게" · 다른 사람을 고르면 "미래의 너에게", 찾은 뒤엔 "바다정원사에게"
    var letterTitle: String {
        guard sendsToOther else { return "미래의 나에게" }
        guard let recipient else { return "미래의 너에게" }
        return "\(recipient.nickname)에게"
    }

    /// 내일부터 고를 수 있어요
    var earliestDate: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: DateOnly.today.startOfDay()) ?? Date()
    }

    var titleError: String? {
        if let server = serverFieldErrors["title"] { return server }
        return triedSubmit && trimmedTitle.isEmpty ? "제목을 적어 주세요" : nil
    }

    var contentError: String? {
        if let server = serverFieldErrors["content"] { return server }
        return triedSubmit && trimmedContent.isEmpty ? "\(letterTitle) 남길 글을 적어 주세요" : nil
    }

    var recipientError: String? {
        if let server = serverFieldErrors["recipientUserId"] { return server }
        return triedSubmit && sendsToOther && recipient == nil ? "받을 사람을 골라 주세요" : nil
    }

    var conditionError: String? {
        if let server = serverFieldErrors["unlockDate"] ?? serverFieldErrors["unlockLat"] ?? serverFieldErrors["unlockRadiusMeters"] {
            return server
        }
        guard triedSubmit else { return nil }
        switch unlockType {
        case .date: return DateOnly(unlockDate) > .today ? nil : "오늘보다 뒤의 날짜를 골라 주세요"
        case .location: return place == nil ? "열릴 장소를 골라 주세요" : nil
        }
    }

    private var isValid: Bool {
        !trimmedTitle.isEmpty && !trimmedContent.isEmpty && trimmedContent.count <= Self.contentLimit
            && (unlockType == .date ? DateOnly(unlockDate) > .today : place != nil)
            && (!sendsToOther || recipient != nil)
    }

    /// 쓰다 만 게 있으면 나갈 때 물어봐요
    var hasDraft: Bool {
        !trimmedTitle.isEmpty || !trimmedContent.isEmpty || !photos.isEmpty || place != nil
    }

    // MARK: - 받는 사람

    /// 답장 · 미리 정해진 받는 사람
    func prefill(reply: CapsuleReply) {
        title = String("\(reply.title)에 보내는 답장".prefix(Self.titleLimit))
        if let to = reply.to {
            sendsToOther = true
            recipient = to
        }
    }

    func choose(_ profile: PublicProfile) {
        guard !isMe(profile.userId) else { return }
        recipient = PostAuthor(userId: profile.userId, nickname: profile.nickname, profileImageUrl: profile.profileImageUrl)
        serverFieldErrors["recipientUserId"] = nil
    }

    /// 고른 사람을 지우고 다시 찾기
    func clearRecipient() {
        recipient = nil
        recipientQuery = ""
        searchResults = []
        searchedNickname = nil
    }

    func isMe(_ userId: Int64) -> Bool { userId == myUserId }

    func searchRecipient() async {
        let nickname = trimmedRecipientQuery
        guard !nickname.isEmpty else {
            searchResults = []
            searchedNickname = nil
            return
        }
        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await client.data(.searchUsers(nickname: nickname))
            guard nickname == trimmedRecipientQuery else { return }
            searchResults = found
            searchedNickname = nickname
        } catch let error as APIError {
            guard error.kind != .cancelled else { return }
            notice = error.userMessage
        } catch {}
    }

    func removePhoto(_ item: PhotosPickerItem) {
        photos.removeAll { $0 == item }
    }

    func clearServerError(_ field: String) {
        serverFieldErrors[field] = nil
    }

    // MARK: - 봉인

    /// 만든 캡슐 (실패하면 nil — 이유는 notice · 칸 오류에)
    func submit() async -> TimeCapsuleDetail? {
        guard !isSubmitting else { return nil }
        triedSubmit = true
        serverFieldErrors = [:]
        guard isValid else {
            notice = "빈칸을 채워 주세요"
            return nil
        }
        isSubmitting = true
        defer { isSubmitting = false }

        // 1. 사진 올리기
        var mediaIds: [Int64] = []
        if !photos.isEmpty {
            mediaIds = await upload.upload(photos)
            if mediaIds.isEmpty {
                if case .failed(let message) = upload.phase { notice = message }
                return nil
            }
        }

        // 2. 봉인
        var body = TimeCapsuleCreateRequest(title: trimmedTitle, content: trimmedContent,
                                            unlockType: unlockType, mediaIds: mediaIds,
                                            recipientUserId: isToOther ? recipient?.userId : nil)
        switch unlockType {
        case .date:
            body.unlockDate = DateOnly(unlockDate)
        case .location:
            body.unlockLat = place?.lat
            body.unlockLng = place?.lng
            body.unlockRadiusMeters = radius
            let name = place?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            body.placeName = (name?.isEmpty ?? true) ? nil : String(name!.prefix(Self.titleLimit))
        }
        do {
            let created = try await client.data(.createTimeCapsule(body))
            let skipped = upload.skipped.count
            if skipped > 0 { notice = "사진 \(skipped)장은 넣지 못했어요" }
            return created
        } catch let error as APIError {
            guard error.kind != .cancelled else { return nil }
            if error.code == .userNotFound, isToOther {
                // 고른 사이에 탈퇴했거나 이용이 막힌 사람
                recipient = nil
                serverFieldErrors = ["recipientUserId": "이 사람에게는 보낼 수 없어요. 다른 사람을 골라 주세요"]
                notice = "받는 사람을 찾을 수 없어요"
                return nil
            }
            serverFieldErrors = error.fieldErrors
            notice = error.userMessage
            return nil
        } catch {
            return nil
        }
    }

    // MARK: - 미리보기

    private func loadPreviews() async {
        let wanted = Set(photos)
        previews = previews.filter { wanted.contains($0.key) }
        for item in photos where previews[item] == nil {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = Self.thumbnail(data, maxPixel: 240) else { continue }
            // 고르는 사이에 빠졌을 수 있어요
            if photos.contains(item) { previews[item] = image }
        }
    }

    private nonisolated static func thumbnail(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}
