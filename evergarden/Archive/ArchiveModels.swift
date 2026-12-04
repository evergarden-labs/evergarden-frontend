//
//  ArchiveModels.swift
//  evergarden
//
//  아카이브 · 미디어 모델 — evergardenapi.yaml '아카이브' · '미디어' · '공동 편집' 스키마
//  필드 이름은 백엔드 DTO와 같습니다.
//
//  - 여행 기간(startDate/endDate)은 서버가 담긴 사진의 촬영 시각으로 계산해요. 입력받지 않아요 (ADR-030)
//  - 배치(layout)는 쪽(page) 안에서의 비율이에요(ADR-076). rotation은 시계 방향 각도(도)
//  - 디자인 · 스티커 그림은 키만 오가요. 그림 찾기는 ArchiveArt.swift (ADR-071, ADR-072)
//
import Foundation

// MARK: - 테마 · 상태

/// 책 · 폴라로이드 · 앨범 · 스크랩북
nonisolated enum ArchiveTheme: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case book = "BOOK"
    case polaroid = "POLAROID"
    case album = "ALBUM"
    case scrapbook = "SCRAPBOOK"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .book: "책"
        case .polaroid: "폴라로이드"
        case .album: "앨범"
        case .scrapbook: "스크랩북"
        }
    }

    /// 이 테마에 맞는 design_key 접두사 — 서버는 접두사만 검사해요 (ADR-071)
    var designKeyPrefix: String {
        switch self {
        case .book, .album: ArchiveCover.keyPrefix
        case .polaroid: PolaroidFrame.keyPrefix
        case .scrapbook: ScrapTape.keyPrefix
        }
    }

    /// 테마를 고르면 먼저 골라 두는 디자인
    var defaultDesignKey: String {
        switch self {
        case .book, .album: ArchiveCover.forest.designKey
        case .polaroid: PolaroidFrame.white.designKey
        case .scrapbook: ScrapTape.pink.designKey
        }
    }

    /// 테마를 바꿀 때 디자인 키도 같이 보내야 해요 (ADR-071). 접두사가 맞으면 그대로, 아니면 기본값
    func designKey(keeping current: String?) -> String {
        if let current, current.hasPrefix(designKeyPrefix) { return current }
        return defaultDesignKey
    }
}

/// `NONE` 혼자 · `OPEN` 공동 편집 중 · `CLOSED` 종료(조회만)
nonisolated enum CollaborationStatus: String, Codable, Hashable, Sendable {
    case none = "NONE"
    case open = "OPEN"
    case closed = "CLOSED"
}

nonisolated enum CollaboratorRole: String, Codable, Hashable, Sendable {
    case owner = "OWNER"
    case editor = "EDITOR"
}

nonisolated enum CollaboratorStatus: String, Codable, Hashable, Sendable {
    case invited = "INVITED"
    case joined = "JOINED"
    case left = "LEFT"
}

// MARK: - 미디어

nonisolated enum MediaType: String, Codable, Hashable, Sendable {
    case image = "IMAGE"
    case video = "VIDEO"
}

/// `PENDING` 주소만 받음 · `READY` 올리기 끝 — READY만 아카이브에 담을 수 있어요 (ADR-023)
nonisolated enum MediaStatus: String, Codable, Hashable, Sendable {
    case pending = "PENDING"
    case ready = "READY"
}

nonisolated struct Media: Decodable, Hashable, Sendable, Identifiable {
    let mediaId: Int64
    let status: MediaStatus
    let type: MediaType
    let url: URL
    /// 사진은 줄인 이미지, **영상은 항상 nil** (ADR-052) — 영상은 url에서 첫 프레임을 앱이 그려요
    let thumbnailUrl: URL?
    let width: Int?
    let height: Int?
    /// 영상만
    let durationMs: Int?
    let sizeBytes: Int64?
    /// EXIF 촬영 시각 · 좌표 (없으면 nil)
    let takenAt: Date?
    let lat: Double?
    let lng: Double?
    let createdAt: Date?

    var id: Int64 { mediaId }

    /// 목록 · 작은 칸에 쓸 주소
    var previewUrl: URL { thumbnailUrl ?? url }

    /// 가로 ÷ 세로. 모르면 nil
    var aspectRatio: Double? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        return Double(width) / Double(height)
    }
}

/// POST /media/upload-urls 의 파일 한 개
nonisolated struct MediaUploadFile: Encodable, Sendable {
    let fileName: String
    /// image/jpeg · image/png · image/heic · image/webp · video/mp4 · video/quicktime
    let contentType: String
    let sizeBytes: Int64
    /// 영상이면 width · height · durationMs 필수 (ADR-052). 사진은 서버가 EXIF에서 읽음
    var width: Int? = nil
    var height: Int? = nil
    var durationMs: Int? = nil
}

nonisolated struct MediaUploadURLsBody: Encodable, Sendable {
    /// 1 ~ 20개
    let files: [MediaUploadFile]
}

/// 보낸 순서 그대로 돌아와요. uploadUrl에 파일을 PUT (이 API가 아니라 스토리지로 직접)
nonisolated struct MediaUploadTicket: Decodable, Hashable, Sendable {
    let mediaId: Int64
    let uploadUrl: URL
    let expiresAt: Date
}

nonisolated struct MediaCompleteBody: Encodable, Sendable {
    /// 1 ~ 20개
    let mediaIds: [Int64]
}

/// 400 MEDIA_UPLOAD_INCOMPLETE 의 details — 스토리지에 아직 안 올라온 항목
nonisolated struct IncompleteMedia: Decodable, Sendable {
    let mediaIds: [Int64]
}

/// 미디어 제한 (서버 검증과 같음)
nonisolated enum MediaLimit {
    static let imageBytes: Int64 = 10 * 1024 * 1024
    static let videoBytes: Int64 = 200 * 1024 * 1024
    /// 한 번에 주소를 받을 · 완료할 · 담을 수 있는 개수
    static let batch = 20
}

// MARK: - 배치 · 항목 · 스티커

/// 테마 캔버스 위 배치. rotation은 시계 방향(도)
/// - page: 놓인 쪽(0부터, 최대 99 · ADR-076). 서버는 늘 보내고, 요청에서 빼면 0이에요.
///   보낼 때 nil이면 필드를 빼요
/// - x · width는 그 쪽 폭에 대한 비율, y · height는 그 쪽 높이에 대한 비율(0 ~ 1)
nonisolated struct ArchiveLayout: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var rotation: Double = 0
    var page: Int? = nil

    init(x: Double, y: Double, width: Double, height: Double, rotation: Double = 0, page: Int? = nil) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.rotation = rotation
        self.page = page
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        x = try container.decode(Double.self, forKey: .x)
        y = try container.decode(Double.self, forKey: .y)
        width = try container.decode(Double.self, forKey: .width)
        height = try container.decode(Double.self, forKey: .height)
        rotation = try container.decodeIfPresent(Double.self, forKey: .rotation) ?? 0
        page = try container.decodeIfPresent(Int.self, forKey: .page)
    }

    private enum CodingKeys: String, CodingKey { case x, y, width, height, rotation, page }
}

/// 아카이브에 놓인 사진 · 영상 한 건. 같은 사진을 두 번 놓으면 itemId가 달라요
nonisolated struct ArchiveItem: Decodable, Hashable, Sendable, Identifiable {
    let itemId: Int64
    let media: Media
    var sortOrder: Int
    var layout: ArchiveLayout
    /// 사진에 붙인 짧은 글 (ADR-029, 300자)
    var caption: String?
    var isCover: Bool

    var id: Int64 { itemId }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        itemId = try container.decode(Int64.self, forKey: .itemId)
        media = try container.decode(Media.self, forKey: .media)
        sortOrder = try container.decode(Int.self, forKey: .sortOrder)
        layout = try container.decode(ArchiveLayout.self, forKey: .layout)
        // 지운 캡션은 빈 문자열로 와요(아래 ArchiveItemUpdateBody 참고) → nil로
        caption = try container.decodeIfPresent(String.self, forKey: .caption)
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        isCover = try container.decodeIfPresent(Bool.self, forKey: .isCover) ?? false
    }

    private enum CodingKeys: String, CodingKey { case itemId, media, sortOrder, layout, caption, isCover }
}

/// 붙인 스티커 · 깃발 한 개 (ADR-072). 항상 사진 위, 스티커끼리는 zOrder 순
nonisolated struct ArchiveDecoration: Decodable, Hashable, Sendable, Identifiable {
    let decorationId: Int64
    let stickerKey: String
    var layout: ArchiveLayout
    var zOrder: Int
    /// 누가 붙였는지 (공동 편집 표시용)
    let createdByUserId: Int64

    var id: Int64 { decorationId }
    /// 앱이 모르는 키면 nil → 그리지 않고 건너뜀
    var sticker: ArchiveSticker? { ArchiveSticker(stickerKey: stickerKey) }
}

/// 가져온 아카이브의 빈 자리 하나 (ADR-057)
nonisolated struct ArchiveLayoutSlot: Decodable, Hashable, Sendable {
    let sortOrder: Int
    let layout: ArchiveLayout
}

// MARK: - 함께하는 사람

nonisolated struct Collaborator: Decodable, Hashable, Sendable, Identifiable {
    let userId: Int64
    let nickname: String
    let profileImageUrl: URL?
    let role: CollaboratorRole
    let status: CollaboratorStatus
    let invitedAt: Date?
    let joinedAt: Date?

    var id: Int64 { userId }
}

/// 다른 사용자에게 보이는 정보 — 초대할 사람 찾기 (GET /users/search)
nonisolated struct PublicProfile: Decodable, Hashable, Sendable, Identifiable {
    let userId: Int64
    let nickname: String
    let profileImageUrl: URL?
    let postCount: Int

    var id: Int64 { userId }
}

/// 실시간 편집 접속 정보 (ADR-051, docs/realtime-editing.md)
nonisolated struct CollaborationSession: Decodable, Sendable {
    let websocketUrl: URL
    /// `/topic/archives/{archiveId}`
    let topic: String
    let activeEditors: [Collaborator]
}

// MARK: - 아카이브

/// 목록 한 칸 (ARCH-03 · ARCH-04)
nonisolated struct ArchiveSummary: Decodable, Hashable, Sendable, Identifiable {
    let archiveId: Int64
    let title: String
    let theme: ArchiveTheme
    let designKey: String
    /// 대표 사진 (ARCH-08). 지정 안 했으면 nil
    let coverImageUrl: URL?
    /// 촬영 시각 중 가장 이른 날 · 늦은 날. 촬영 정보 있는 사진이 없으면 nil (ADR-030)
    let startDate: DateOnly?
    let endDate: DateOnly?
    let itemCount: Int
    let collaborationStatus: CollaborationStatus
    let myRole: CollaboratorRole
    let linkedTripId: Int64?
    let createdAt: Date

    var id: Int64 { archiveId }
}

/// 상세 (ARCH-05). 편집 · 설정 요청 대부분이 이 모양으로 돌아와요
nonisolated struct ArchiveDetail: Decodable, Hashable, Sendable, Identifiable {
    let archiveId: Int64
    let title: String
    let theme: ArchiveTheme
    let designKey: String
    let coverImageUrl: URL?
    let startDate: DateOnly?
    let endDate: DateOnly?
    let itemCount: Int
    let collaborationStatus: CollaborationStatus
    let myRole: CollaboratorRole
    let linkedTripId: Int64?
    let createdAt: Date
    /// sortOrder 오름차순. 꾸미기에서 한 건 저장하면 그 항목만 바꿔 끼워요
    var items: [ArchiveItem]
    let collaborators: [Collaborator]
    /// zOrder 오름차순. 꾸미기에서 붙이기 · 옮기기 · 떼기 결과를 바꿔 끼워요
    var decorations: [ArchiveDecoration]
    /// 복제해서 만든 아카이브면 원본 (ADR-005)
    let originArchiveId: Int64?
    /// 커뮤니티에서 가져온(ARCH-16) 아카이브의 빈 자리 안내 — 사진 없이 윤곽만 그려요. 그 외엔 nil (ADR-057)
    /// API 명세엔 아직 없고 서버 응답에만 있어요
    let layoutTemplate: [ArchiveLayoutSlot]?

    var id: Int64 { archiveId }

    var summary: ArchiveSummary {
        ArchiveSummary(archiveId: archiveId, title: title, theme: theme, designKey: designKey,
                       coverImageUrl: coverImageUrl, startDate: startDate, endDate: endDate,
                       itemCount: itemCount, collaborationStatus: collaborationStatus, myRole: myRole,
                       linkedTripId: linkedTripId, createdAt: createdAt)
    }
}

extension ArchiveSummary {
    var isOwner: Bool { myRole == .owner }
    /// 공동 편집이 끝나면 조회만 (ADR-017)
    var isReadOnly: Bool { collaborationStatus == .closed }
}

extension ArchiveDetail {
    var isOwner: Bool { myRole == .owner }
    var isReadOnly: Bool { collaborationStatus == .closed }
}

// MARK: - 요청 본문

/// POST /archives (ARCH-01). designKey 접두사가 테마와 맞아야 해요
nonisolated struct ArchiveCreateBody: Encodable, Sendable {
    /// 1 ~ 60자
    let title: String
    let theme: ArchiveTheme
    let designKey: String
    /// 연결할 여행 (선택 — ADR-001). 연결해도 기간은 사진으로 계산 (ADR-030)
    var tripId: Int64? = nil
}

/// PATCH /archives/{id}. 보낸 필드만 바뀌어요. **theme을 보낼 땐 designKey도 꼭 같이** (ADR-071)
nonisolated struct ArchiveUpdateBody: Encodable, Sendable {
    var title: String? = nil
    var theme: ArchiveTheme? = nil
    var designKey: String? = nil

    /// 테마 바꾸기 — 디자인 키를 함께 넣어 줌
    static func theme(_ theme: ArchiveTheme, designKey: String) -> Self {
        Self(theme: theme, designKey: designKey)
    }
}

/// POST /archives/{id}/items — 1 ~ 20개. layout을 빼면 서버가 한 쪽에 3장씩 기본 배치를 채워요(ADR-076).
/// 앱은 테마 장수에 맞춘 쪽 · 자리를 보내요(ArchiveSlots.newLayouts)
nonisolated struct ArchiveItemsAddBody: Encodable, Sendable {
    struct Item: Encodable, Sendable {
        let mediaId: Int64
        var layout: ArchiveLayout? = nil
        var caption: String? = nil
    }
    let items: [Item]
}

/// PATCH /archives/{id}/items/{itemId}. 보낸 필드만 바뀌어요
nonisolated struct ArchiveItemUpdateBody: Encodable, Sendable {
    var sortOrder: Int? = nil
    var layout: ArchiveLayout? = nil
    var caption: String? = nil
    /// 캡션 지우기 — **빈 문자열로 보내요.** 서버는 `"caption": null`을 '안 보냄'으로 처리해서
    /// null로는 지워지지 않아요(null만 보내면 400 INVALID_REQUEST). 2026-12-04 서버에서 확인
    var clearCaption = false

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(sortOrder, forKey: .sortOrder)
        try container.encodeIfPresent(layout, forKey: .layout)
        try container.encodeIfPresent(clearCaption ? "" : caption, forKey: .caption)
    }

    private enum CodingKeys: String, CodingKey { case sortOrder, layout, caption }
}

/// PUT /archives/{id}/items/layout — 아카이브의 **모든** 항목을 보내야 해요 (부분 전송 거부)
nonisolated struct ArchiveLayoutBody: Encodable, Sendable {
    struct Item: Encodable, Sendable {
        let itemId: Int64
        let sortOrder: Int
        let layout: ArchiveLayout
    }
    let items: [Item]

    init(items: [ArchiveItem]) {
        self.items = items.map { Item(itemId: $0.itemId, sortOrder: $0.sortOrder, layout: $0.layout) }
    }
}

/// POST /archives/{id}/decorations. 스티커 rotation은 −180 ~ 180
nonisolated struct ArchiveDecorationCreateBody: Encodable, Sendable {
    let stickerKey: String
    let layout: ArchiveLayout
}

/// PATCH /archives/{id}/decorations/{decorationId}. 보낸 필드만 바뀌어요
nonisolated struct ArchiveDecorationUpdateBody: Encodable, Sendable {
    var layout: ArchiveLayout? = nil
    var zOrder: Int? = nil
}

nonisolated struct ArchiveCoverBody: Encodable, Sendable {
    let itemId: Int64
}

nonisolated struct ArchiveTripLinkBody: Encodable, Sendable {
    let tripId: Int64
}

nonisolated struct ArchiveDuplicateBody: Encodable, Sendable {
    /// 복사본 이름. nil이면 원본 이름
    var title: String? = nil
}

nonisolated struct CollaboratorInviteBody: Encodable, Sendable {
    let userId: Int64
}
