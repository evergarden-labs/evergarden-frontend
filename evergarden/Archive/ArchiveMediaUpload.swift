//
//  ArchiveMediaUpload.swift
//  evergarden
//
//  사진 · 영상을 아카이브에 넣기 (MEDIA-01 · ARCH-06)
//  1. 고른 파일을 임시 폴더로 받아 형식 · 크기 · (영상) 가로세로 · 길이를 읽음
//  2. POST /media/upload-urls 로 올릴 주소를 받음 (한 번에 최대 20개)
//  3. 주소마다 파일을 직접 PUT — 서명에 Content-Type과 크기가 들어 있어 둘이 정확히 같아야 해요
//  4. POST /media/complete → READY (사진은 서버가 EXIF 촬영 시각 · 좌표를 읽음)
//  5. POST /archives/{id}/items 로 담기 (배치는 서버가 테마 기본값으로 채움)
//  타임캡슐은 1 ~ 4만 쓰고(`upload`) 받은 mediaId를 만들기 요청에 넣어요
//
//  사진 원본(HEIC · JPEG)을 그대로 올려야 EXIF가 남아요. 그래서 PhotosPicker는 `.current` 인코딩으로 받고,
//  서버가 받지 않는 형식(GIF · RAW 등)이나 10MB가 넘는 사진만 JPEG으로 바꿔요 — 이때도 EXIF는 옮겨 담아요.
//  영상은 바꾸지 않아요. 200MB를 넘으면 건너뛰고 알려 줘요.
//
import AVFoundation
import CoreTransferable
import ImageIO
import Observation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 진행 상태

@Observable
final class ArchiveMediaUpload {
    enum Phase: Equatable {
        case idle
        /// 사진 앱에서 파일을 받는 중
        case preparing
        /// 스토리지로 올리는 중
        case uploading
        /// 아카이브에 담는 중
        case saving
        case finished
        case failed(String)
    }

    /// 못 넣은 파일과 이유
    struct Skipped: Identifiable, Equatable {
        let id = UUID()
        let reason: String
    }

    private(set) var phase: Phase = .idle
    /// 이번에 고른 개수
    private(set) var total = 0
    /// 0 ~ 1 — 받기 · 올리기 · 담기를 합친 진행률
    private(set) var progress: Double = 0
    private(set) var added: [ArchiveItem] = []
    private(set) var skipped: [Skipped] = []

    var isRunning: Bool {
        switch phase {
        case .preparing, .uploading, .saving: true
        default: false
        }
    }

    /// 화면 문구 — "사진 3장 올리는 중"
    var statusText: String {
        switch phase {
        case .idle: ""
        case .preparing: "사진 \(total)장 준비하는 중"
        case .uploading: "사진 \(total)장 올리는 중"
        case .saving: "아카이브에 담는 중"
        case .finished:
            skipped.isEmpty ? "\(added.count)장을 담았어요"
                            : "\(added.count)장을 담았어요 · \(skipped.count)장은 못 넣었어요"
        case .failed(let message): message
        }
    }

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private let storage: MediaStorageUploader
    @ObservationIgnored private var sentBytes: [Int64: Int64] = [:]
    @ObservationIgnored private var uploadTotalBytes: Int64 = 1

    init(client: APIClient = .shared, storage: MediaStorageUploader = MediaStorageUploader()) {
        self.client = client
        self.storage = storage
    }

    func reset() {
        phase = .idle
        total = 0
        progress = 0
        added = []
        skipped = []
    }

    /// 고른 항목을 올리고 아카이브에 담음. 담긴 항목을 돌려줘요 (실패하면 빈 배열)
    /// - needsCover: 아카이브에 대표 사진이 없으면 true — 처음 담긴 사진을 대표로 정해요
    ///   (서버는 대표를 자동으로 정하지 않아서, 안 정하면 책장에 빈 표지로 보여요)
    /// - layouts: 실제로 담기는 장수를 받아 쪽 · 자리를 돌려줘요. 빈 배열이면 서버 기본 배치
    @discardableResult
    func run(_ items: [PhotosPickerItem], archiveId: Int64, needsCover: Bool = false,
             layouts: (Int) -> [ArchiveLayout] = { _ in [] }) async -> [ArchiveItem] {
        guard !items.isEmpty, !isRunning else { return [] }
        reset()
        let ready = await prepareAndUpload(items)
        guard !ready.isEmpty else { return [] }

        do {
            // 5. 아카이브에 담기
            let placed = layouts(ready.count)
            let bodies = ready.enumerated().map { index, mediaId in
                ArchiveItemsAddBody.Item(mediaId: mediaId, layout: index < placed.count ? placed[index] : nil)
            }
            added = try await client.data(.addArchiveItems(archiveId: archiveId, bodies))
            // 대표 사진 — 영상은 대표가 될 수 없어요. 실패해도 담기는 끝났으니 넘어감
            if needsCover, let first = added.first(where: { $0.media.type == .image }) {
                _ = try? await client.data(.setArchiveCover(id: archiveId, itemId: first.itemId))
            }
            progress = 1
            phase = .finished
            return added
        } catch let error as APIError {
            if error.kind == .cancelled { return finishCancelled() }
            phase = .failed(error.userMessage)
            return []
        } catch {
            phase = .failed("잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요.")
            return []
        }
    }

    /// 1 ~ 4단계만 — 올려서 READY가 된 mediaId를 고른 순서대로 돌려줘요 (타임캡슐처럼 아카이브가 아닌 곳에 담을 때)
    /// 실패 · 취소면 빈 배열이고, 이유는 `phase` · `skipped`에 있어요
    func upload(_ items: [PhotosPickerItem]) async -> [Int64] {
        guard !items.isEmpty, !isRunning else { return [] }
        reset()
        let ready = await prepareAndUpload(items)
        if !ready.isEmpty {
            progress = 1
            phase = .finished
        }
        return ready
    }

    /// 1. 파일 받기 → 2. 올릴 주소 → 3. 스토리지 PUT → 4. 끝 알리기 (진행률 0 ~ 0.9)
    private func prepareAndUpload(_ items: [PhotosPickerItem]) async -> [Int64] {
        total = min(items.count, MediaLimit.batch)
        let picked = Array(items.prefix(MediaLimit.batch))

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("archive-upload-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        // 1. 파일 받기 (진행률 0 ~ 0.2)
        phase = .preparing
        var prepared: [PreparedMedia] = []
        for (index, item) in picked.enumerated() {
            do {
                prepared.append(try await MediaPreparer.prepare(item, in: workDir, index: index))
            } catch let problem as MediaPrepareProblem {
                skipped.append(Skipped(reason: problem.message))
            } catch {
                skipped.append(Skipped(reason: MediaPrepareProblem.unreadable.message))
            }
            progress = 0.2 * Double(index + 1) / Double(picked.count)
        }
        guard !Task.isCancelled else { return finishCancelledIds() }
        guard !prepared.isEmpty else {
            phase = .failed(skipped.first?.reason ?? MediaPrepareProblem.unreadable.message)
            return []
        }

        do {
            // 2. 올릴 주소
            phase = .uploading
            let tickets = try await client.data(.mediaUploadURLs(prepared.map(\.file)))
            guard tickets.count == prepared.count else { throw APIError.invalidResponse(status: 200) }

            // 3. 스토리지로 PUT (진행률 0.2 ~ 0.85) — 동시에 3개씩
            let pairs = Array(zip(prepared, tickets))
            uploadTotalBytes = max(1, pairs.reduce(Int64(0)) { $0 + $1.0.file.sizeBytes })
            sentBytes = [:]
            var uploaded: [Int64] = []
            try await withThrowingTaskGroup(of: (Int64, Bool).self) { group in
                var next = 0
                func addNext() {
                    guard next < pairs.count else { return }
                    let (media, ticket) = pairs[next]
                    next += 1
                    group.addTask { [storage] in
                        let ok = await storage.put(media, to: ticket.uploadUrl) { sent in
                            Task { @MainActor [weak self] in self?.didSend(sent, mediaId: ticket.mediaId) }
                        }
                        return (ticket.mediaId, ok)
                    }
                }
                for _ in 0..<3 { addNext() }
                while let (mediaId, ok) = try await group.next() {
                    if ok { uploaded.append(mediaId) } else { skipped.append(Skipped(reason: "올리다가 끊긴 파일이 있어요")) }
                    addNext()
                }
            }
            guard !Task.isCancelled else { return finishCancelledIds() }
            guard !uploaded.isEmpty else {
                phase = .failed("사진을 올리지 못했어요. 인터넷 연결을 확인하고 다시 시도해 주세요.")
                return []
            }
            // 고른 순서대로 담기
            let order = tickets.map(\.mediaId).filter(uploaded.contains)

            // 4. 올리기 끝 알리기 — 스토리지에 아직 안 보이는 항목은 빼고 한 번 더
            phase = .saving
            progress = 0.9
            let ready = try await complete(order)
            guard !ready.isEmpty else {
                phase = .failed("사진을 올리지 못했어요. 잠시 후 다시 시도해 주세요.")
                return []
            }
            return ready
        } catch let error as APIError {
            if error.kind == .cancelled { return finishCancelledIds() }
            phase = .failed(error.userMessage)
            return []
        } catch {
            phase = .failed("잠시 문제가 생겼어요. 잠시 후 다시 시도해 주세요.")
            return []
        }
    }

    private func complete(_ mediaIds: [Int64]) async throws -> [Int64] {
        do {
            let media = try await client.data(.completeMedia(mediaIds))
            return mediaIds.filter { id in media.contains { $0.mediaId == id && $0.status == .ready } }
        } catch let error as APIError where error.code == .mediaUploadIncomplete {
            let missing = error.serverError?.details(as: IncompleteMedia.self)?.mediaIds ?? []
            let rest = mediaIds.filter { !missing.contains($0) }
            skipped += missing.map { _ in Skipped(reason: "올리다가 끊긴 파일이 있어요") }
            guard !rest.isEmpty, rest.count < mediaIds.count else { return [] }
            return try await complete(rest)
        }
    }

    private func didSend(_ sent: Int64, mediaId: Int64) {
        guard phase == .uploading else { return }
        sentBytes[mediaId] = sent
        let sum = sentBytes.values.reduce(0, +)
        progress = 0.2 + 0.65 * min(1, Double(sum) / Double(uploadTotalBytes))
    }

    private func finishCancelled() -> [ArchiveItem] {
        phase = .idle
        return []
    }

    private func finishCancelledIds() -> [Int64] {
        phase = .idle
        return []
    }
}

// MARK: - 파일 준비

/// 올릴 준비가 된 파일 한 개
nonisolated struct PreparedMedia: Sendable {
    let fileURL: URL
    let file: MediaUploadFile
}

nonisolated enum MediaPrepareProblem: Error {
    case unreadable
    case unsupported
    case imageTooLarge
    case videoTooLarge

    var message: String {
        switch self {
        case .unreadable: "사진을 불러오지 못했어요. iCloud에만 있는 사진이면 잠시 뒤 다시 시도해 주세요."
        case .unsupported: "넣을 수 없는 형식의 파일이 있어요."
        case .imageTooLarge: "10MB가 넘는 사진은 넣을 수 없어요."
        case .videoTooLarge: "200MB가 넘는 영상은 넣을 수 없어요."
        }
    }
}

nonisolated enum MediaPreparer {
    /// 서버가 받는 형식 → MIME
    private static let imageTypes: [(UTType, String)] = [
        (.jpeg, "image/jpeg"), (.png, "image/png"), (.heic, "image/heic"), (.webP, "image/webp"),
    ]
    private static let videoTypes: [(UTType, String)] = [
        (.mpeg4Movie, "video/mp4"), (.quickTimeMovie, "video/quicktime"),
    ]

    static func prepare(_ item: PhotosPickerItem, in dir: URL, index: Int) async throws -> PreparedMedia {
        let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
        if isVideo {
            guard let picked = try await item.loadTransferable(type: PickedMovie.self) else {
                throw MediaPrepareProblem.unreadable
            }
            let url = try moveIntoWorkDir(picked.url, dir: dir, index: index)
            return try await prepareVideo(url)
        }
        guard let picked = try await item.loadTransferable(type: PickedImage.self) else {
            throw MediaPrepareProblem.unreadable
        }
        let url = try moveIntoWorkDir(picked.url, dir: dir, index: index)
        return try prepareImage(url, dir: dir, index: index)
    }

    // 사진

    static func prepareImage(_ url: URL, dir: URL, index: Int) throws -> PreparedMedia {
        let type = UTType(filenameExtension: url.pathExtension) ?? .image
        let size = fileSize(url)
        if let mime = imageTypes.first(where: { type.conforms(to: $0.0) })?.1, size <= MediaLimit.imageBytes {
            let pixels = pixelSize(url)
            return PreparedMedia(fileURL: url, file: MediaUploadFile(fileName: url.lastPathComponent,
                                                                     contentType: mime, sizeBytes: size,
                                                                     width: pixels?.width, height: pixels?.height))
        }
        // 받지 않는 형식이거나 너무 큰 사진 → JPEG (긴 변 4032px까지, EXIF 유지)
        let jpegURL = dir.appendingPathComponent("photo-\(index)-converted.jpg")
        guard ImageTranscoder.jpeg(from: url, to: jpegURL, maxPixel: 4032, quality: 0.85) else {
            throw MediaPrepareProblem.unsupported
        }
        let jpegSize = fileSize(jpegURL)
        guard jpegSize <= MediaLimit.imageBytes else { throw MediaPrepareProblem.imageTooLarge }
        let pixels = pixelSize(jpegURL)
        return PreparedMedia(fileURL: jpegURL, file: MediaUploadFile(fileName: jpegURL.lastPathComponent,
                                                                     contentType: "image/jpeg", sizeBytes: jpegSize,
                                                                     width: pixels?.width, height: pixels?.height))
    }

    // 영상 — 가로 · 세로 · 길이는 앱이 읽어서 보내야 해요 (ADR-052)

    static func prepareVideo(_ url: URL) async throws -> PreparedMedia {
        let type = UTType(filenameExtension: url.pathExtension) ?? .movie
        guard let mime = videoTypes.first(where: { type.conforms(to: $0.0) })?.1 else {
            throw MediaPrepareProblem.unsupported
        }
        let size = fileSize(url)
        guard size <= MediaLimit.videoBytes else { throw MediaPrepareProblem.videoTooLarge }

        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw MediaPrepareProblem.unreadable
        }
        let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)
        // 세로로 찍은 영상은 transform으로 돌아가 있어요 — 화면에 보이는 방향 기준
        let shown = natural.applying(transform)
        let width = Int(abs(shown.width).rounded())
        let height = Int(abs(shown.height).rounded())
        let ms = Int((duration.seconds * 1000).rounded())
        guard width > 0, height > 0, ms > 0 else { throw MediaPrepareProblem.unreadable }

        return PreparedMedia(fileURL: url, file: MediaUploadFile(fileName: url.lastPathComponent, contentType: mime,
                                                                 sizeBytes: size, width: width, height: height,
                                                                 durationMs: ms))
    }

    // 도우미

    /// 화면에 보이는 방향 기준 가로 · 세로 픽셀.
    /// 서버는 JPEG · PNG만 크기를 읽고(HEIC · WEBP는 못 읽음) 못 읽으면 앱이 보낸 값을 그대로 둬요
    static func pixelSize(_ url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { return nil }
        // EXIF 방향 5 ~ 8은 90도 돌아간 사진
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }

    static func fileSize(_ url: URL) -> Int64 {
        let value = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        return Int64(value ?? 0)
    }

    /// 사진 앱이 준 임시 파일은 곧 지워져서, 작업 폴더로 옮겨 둠 (이름이 겹치지 않게 순번을 붙임)
    private static func moveIntoWorkDir(_ url: URL, dir: URL, index: Int) throws -> URL {
        guard url.deletingLastPathComponent() != dir else { return url }
        let target = dir.appendingPathComponent("\(index)-\(url.lastPathComponent)")
        try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: url, to: target)
        return target
    }
}

/// PhotosPicker에서 사진을 파일로 받음 (원본 형식 그대로)
nonisolated struct PickedImage: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            PickedImage(url: try copyToTemporary(received.file))
        }
    }
}

/// PhotosPicker에서 영상을 파일로 받음 — 메모리에 올리지 않게 Data가 아니라 파일로
nonisolated struct PickedMovie: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            PickedMovie(url: try copyToTemporary(received.file))
        }
    }
}

/// 받은 파일은 이 클로저가 끝나면 지워져서 복사해 둠
private nonisolated func copyToTemporary(_ source: URL) throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let target = dir.appendingPathComponent(source.lastPathComponent)
    try FileManager.default.copyItem(at: source, to: target)
    return target
}

// MARK: - JPEG 바꾸기

nonisolated enum ImageTranscoder {
    /// 원본 메타데이터(EXIF · GPS)를 옮겨 담은 JPEG을 만듦. 방향은 픽셀에 반영하고 Orientation은 1로
    static func jpeg(from source: URL, to target: URL, maxPixel: Int, quality: Double) -> Bool {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              CGImageSourceGetCount(imageSource) > 0 else { return false }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(imageSource, 0, options as CFDictionary),
              let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return false }

        var properties = (CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]) ?? [:]
        properties[kCGImagePropertyOrientation] = 1
        properties[kCGImagePropertyPixelWidth] = image.width
        properties[kCGImagePropertyPixelHeight] = image.height
        if var tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            properties[kCGImagePropertyTIFFDictionary] = tiff
        }
        properties[kCGImageDestinationLossyCompressionQuality] = quality
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }
}

// MARK: - 스토리지 PUT

/// 서명된 주소로 파일을 직접 올림. 우리 서버가 아니라서 토큰을 붙이지 않아요
nonisolated final class MediaStorageUploader: Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// 성공하면 true. 네트워크가 끊기면 한 번 더 시도
    func put(_ media: PreparedMedia, to url: URL, onProgress: @escaping @Sendable (Int64) -> Void) async -> Bool {
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        // 서명에 들어 있는 값 — 다르면 403 SignatureDoesNotMatch
        request.setValue(media.file.contentType, forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 300

        for attempt in 0..<2 {
            do {
                let delegate = UploadProgressDelegate(onProgress)
                let (_, response) = try await session.upload(for: request, fromFile: media.fileURL, delegate: delegate)
                if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) { return true }
                return false
            } catch is CancellationError {
                return false
            } catch {
                if attempt == 0, (error as? URLError)?.code != .cancelled { continue }
                return false
            }
        }
        return false
    }
}

private nonisolated final class UploadProgressDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    private let onProgress: @Sendable (Int64) -> Void

    init(_ onProgress: @escaping @Sendable (Int64) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        onProgress(totalBytesSent)
    }
}
