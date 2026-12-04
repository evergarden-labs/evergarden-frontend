//
//  ArchiveAPI.swift
//  evergarden
//
//  아카이브 · 미디어 요청 정의 (evergardenapi.yaml 아카이브 · 미디어 · 공동 편집 태그 · ARCH-01 ~ ARCH-20, MEDIA-01)
//  - 편집 요청은 공동 편집이 끝난 아카이브에서 409 COLLABORATION_CLOSED (ADR-017). 조회는 돼요
//  - 커뮤니티에서 아카이브 가져오기(/posts/{postId}/archive/import)는 커뮤니티 단계에서 추가합니다.
//  - 파일 자체는 이 API가 아니라 uploadUrl(S3)로 PUT 해요 — 사진 올리기 단계에서 추가합니다.
//
//  사용 예:
//    let page = try await APIClient.shared.cursorPage(.archives(cursor: nil))
//    let detail = try await APIClient.shared.data(.archive(id: 3))
//    let tickets = try await APIClient.shared.data(.mediaUploadURLs([file]))
//
import Foundation

// MARK: - 미디어 (MEDIA-01)

nonisolated extension APIRequest where Payload == [MediaUploadTicket], Meta == EmptyMeta {
    /// 올릴 주소 받기. 1 ~ 20개, 보낸 순서대로 돌아옴
    /// 400 INVALID_MEDIA_FORMAT · MEDIA_TOO_LARGE(사진 10MB · 영상 200MB) · INVALID_REQUEST(영상인데 크기·길이 없음)
    static func mediaUploadURLs(_ files: [MediaUploadFile]) -> Self {
        .post("/media/upload-urls", body: MediaUploadURLsBody(files: files))
    }
}

nonisolated extension APIRequest where Payload == [Media], Meta == EmptyMeta {
    /// 올리기 끝 알리기 → READY. 사진은 서버가 EXIF(촬영 시각·좌표·크기)를 읽음
    /// 400 MEDIA_UPLOAD_INCOMPLETE (details: IncompleteMedia) · 403 NOT_RESOURCE_OWNER
    static func completeMedia(_ mediaIds: [Int64]) -> Self {
        .post("/media/complete", body: MediaCompleteBody(mediaIds: mediaIds))
    }
}

// MARK: - 목록 · 검색

nonisolated extension APIRequest where Payload == [ArchiveSummary], Meta == CursorMeta {
    /// 내 아카이브 + 함께 만드는 아카이브 (ARCH-03). myRole로 구분
    static func archives(cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/archives", query: .cursor(cursor, size: size))
    }

    /// 이름 · 기간 검색 (ARCH-04). keyword와 기간 중 하나는 있어야 함
    /// 기간은 **겹치는** 아카이브를 찾음. 촬영 정보 없는 사진만 있는 아카이브는 기간 검색에 안 잡힘
    /// 400 INVALID_REQUEST(조건 없음) · INVALID_DATE_RANGE(from > to)
    static func searchArchives(keyword: String?, from: DateOnly? = nil, to: DateOnly? = nil,
                               cursor: String?, size: Int = PageSize.default) -> Self {
        .get("/archives/search",
             query: .optional([("keyword", keyword), ("from", from?.description), ("to", to?.description)])
                + .cursor(cursor, size: size))
    }
}

// MARK: - 아카이브

nonisolated extension APIRequest where Payload == ArchiveDetail, Meta == EmptyMeta {
    /// 만들기 (ARCH-01). 처음엔 사진이 없어 기간이 nil
    /// 403 NOT_RESOURCE_OWNER(남의 일정) · 404 TRIP_NOT_FOUND · 409 TRIP_ARCHIVE_ALREADY_LINKED
    static func createArchive(_ body: ArchiveCreateBody) -> Self {
        .post("/archives", body: body)
    }

    /// 상세 (ARCH-05). 403 NOT_RESOURCE_OWNER(참여자 아님) · 404 ARCHIVE_NOT_FOUND
    static func archive(id: Int64) -> Self {
        .get("/archives/\(id)")
    }

    /// 이름 · 테마 · 디자인 바꾸기. theme을 보낼 땐 designKey도 함께 (ADR-071)
    static func updateArchive(id: Int64, _ body: ArchiveUpdateBody) -> Self {
        .patch("/archives/\(id)", body: body)
    }

    /// 배치 한꺼번에 저장. **모든** 항목을 보내야 함 — 일부만 보내면 400
    static func saveArchiveLayout(id: Int64, items: [ArchiveItem]) -> Self {
        .put("/archives/\(id)/items/layout", body: ArchiveLayoutBody(items: items))
    }

    /// 대표 사진 지정 (ARCH-08). 영상은 대표가 될 수 없음 (400)
    static func setArchiveCover(id: Int64, itemId: Int64) -> Self {
        .put("/archives/\(id)/cover", body: ArchiveCoverBody(itemId: itemId))
    }

    /// 여행 연결. 409 TRIP_ARCHIVE_ALREADY_LINKED — 그 일정엔 이미 다른 아카이브가 있음
    static func linkArchiveTrip(id: Int64, tripId: Int64) -> Self {
        .put("/archives/\(id)/trip", body: ArchiveTripLinkBody(tripId: tripId))
    }

    /// 여행 연결 끊기
    static func unlinkArchiveTrip(id: Int64) -> Self {
        .delete("/archives/\(id)/trip")
    }

    /// 복제 — 참여한 적 있는 아카이브를 내 것으로 (ADR-005). title이 nil이면 원본 이름
    static func duplicateArchive(id: Int64, title: String? = nil) -> Self {
        .post("/archives/\(id)/duplicate", body: ArchiveDuplicateBody(title: title))
    }

    /// 공동 편집 마치기 — 소유자만. 이후엔 모두 조회만 (ADR-017)
    static func closeCollaboration(archiveId: Int64) -> Self {
        .post("/archives/\(archiveId)/collaboration/close")
    }
}

nonisolated extension APIRequest where Payload == EmptyData?, Meta == EmptyMeta {
    /// 삭제 — 소유자만
    static func deleteArchive(id: Int64) -> Self {
        .delete("/archives/\(id)")
    }

    /// 사진 · 영상 한 건 빼기 (미디어 파일은 남음)
    static func removeArchiveItem(archiveId: Int64, itemId: Int64) -> Self {
        .delete("/archives/\(archiveId)/items/\(itemId)")
    }

    /// 스티커 떼기
    static func removeArchiveDecoration(archiveId: Int64, decorationId: Int64) -> Self {
        .delete("/archives/\(archiveId)/decorations/\(decorationId)")
    }

    /// 초대 거절. 409 ALREADY_COLLABORATOR — 이미 수락했으면 나가기를 써야 함
    static func declineCollaboration(archiveId: Int64) -> Self {
        .post("/archives/\(archiveId)/collaborators/me/decline")
    }

    /// 공동 편집에서 나가기 — 소유자는 못 나감 (403)
    static func leaveCollaboration(archiveId: Int64) -> Self {
        .delete("/archives/\(archiveId)/collaborators/me")
    }
}

// MARK: - 사진 · 영상 항목

nonisolated extension APIRequest where Payload == [ArchiveItem], Meta == EmptyMeta {
    /// 담기 (ARCH-06). 1 ~ 20개, READY인 미디어만. layout을 빼면 서버가 테마 기본 배치
    /// 404 MEDIA_NOT_FOUND
    static func addArchiveItems(archiveId: Int64, _ items: [ArchiveItemsAddBody.Item]) -> Self {
        .post("/archives/\(archiveId)/items", body: ArchiveItemsAddBody(items: items))
    }
}

nonisolated extension APIRequest where Payload == ArchiveItem, Meta == EmptyMeta {
    /// 한 건 바꾸기 — 순서 · 배치 · 캡션
    static func updateArchiveItem(archiveId: Int64, itemId: Int64, _ body: ArchiveItemUpdateBody) -> Self {
        .patch("/archives/\(archiveId)/items/\(itemId)", body: body)
    }
}

// MARK: - 스티커 (ARCH-19 · ARCH-20)

nonisolated extension APIRequest where Payload == ArchiveDecoration, Meta == EmptyMeta {
    /// 붙이기. stickerKey는 `st_` · `flag_` 접두사, rotation −180 ~ 180
    static func addArchiveDecoration(archiveId: Int64, stickerKey: String, layout: ArchiveLayout) -> Self {
        .post("/archives/\(archiveId)/decorations",
              body: ArchiveDecorationCreateBody(stickerKey: stickerKey, layout: layout))
    }

    /// 옮기기 · 돌리기 · 앞뒤 순서
    static func updateArchiveDecoration(archiveId: Int64, decorationId: Int64, _ body: ArchiveDecorationUpdateBody) -> Self {
        .patch("/archives/\(archiveId)/decorations/\(decorationId)", body: body)
    }
}

// MARK: - 공동 편집

nonisolated extension APIRequest where Payload == Collaborator, Meta == EmptyMeta {
    /// 초대 — 소유자만. 409 ALREADY_INVITED · ALREADY_COLLABORATOR · 404 USER_NOT_FOUND
    static func inviteCollaborator(archiveId: Int64, userId: Int64) -> Self {
        .post("/archives/\(archiveId)/collaborators", body: CollaboratorInviteBody(userId: userId))
    }

    /// 초대 수락. 403 NOT_COLLABORATOR · 409 COLLABORATION_CLOSED · ALREADY_COLLABORATOR
    static func acceptCollaboration(archiveId: Int64) -> Self {
        .post("/archives/\(archiveId)/collaborators/me/accept")
    }
}

nonisolated extension APIRequest where Payload == CollaborationSession, Meta == EmptyMeta {
    /// 실시간 편집 접속 정보 (ADR-051)
    static func collaborationSession(archiveId: Int64) -> Self {
        .get("/archives/\(archiveId)/collaboration/session")
    }
}

nonisolated extension APIRequest where Payload == [PublicProfile], Meta == EmptyMeta {
    /// 닉네임이 **정확히 같은** 사용자 찾기 (초대할 사람)
    static func searchUsers(nickname: String) -> Self {
        .get("/users/search", query: [URLQueryItem(name: "nickname", value: nickname)])
    }
}
