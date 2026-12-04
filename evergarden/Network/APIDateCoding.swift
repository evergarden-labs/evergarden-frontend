//
//  APIDateCoding.swift
//  evergarden
//
//  서버와 주고받는 날짜 형식.
//
//  백엔드(Spring, Jackson time-zone: Asia/Seoul)는 시간대 표시 없이 보냅니다.
//  - date-time (LocalDateTime): "2026-12-02T19:44:12" 또는 "2026-12-02T19:44:12.123456"  → `Date` (KST로 해석)
//  - date      (LocalDate):     "2026-12-19"                                            → `DateOnly`
//
//  날짜만 있는 값(여행 시작일, 타임캡슐 여는 날 등)은 시각·시간대가 끼면 하루가 밀리는 사고가 나므로
//  `Date`가 아니라 `DateOnly`로 받습니다.
//
import Foundation

nonisolated enum APIDateCoding {
    /// 서버 기준 시간대
    static let timeZone = TimeZone(identifier: "Asia/Seoul")!

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = parseDateTime(text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "날짜 형식을 읽을 수 없어요: \(text)")
        }
        return decoder
    }

    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatDateTime(date))
        }
        return encoder
    }

    // MARK: date-time

    /// "2026-12-02T19:44:12", 소수 초, 또는 시간대가 붙은 ISO 8601("...Z", "...+09:00")을 모두 읽습니다.
    static func parseDateTime(_ text: String) -> Date? {
        // 시간대가 붙어 있으면 그대로 따름
        if text.hasSuffix("Z") || text.range(of: #"[+-]\d{2}:?\d{2}$"#, options: .regularExpression) != nil {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: text) { return date }
            iso.formatOptions = [.withInternetDateTime]
            return iso.date(from: text)
        }
        // 시간대가 없으면 KST. 소수 초는 자릿수가 들쭉날쭉하므로 떼고 따로 더함
        let parts = text.split(separator: ".", maxSplits: 1)
        var head = String(parts[0])
        // Java LocalDateTime.toString()은 초가 0이면 "2026-11-20T14:20"처럼 초를 뺌 (오류 details 등)
        if head.range(of: #"T\d{2}:\d{2}$"#, options: .regularExpression) != nil { head += ":00" }
        guard let base = localDateTimeFormatter.date(from: head) else { return nil }
        guard parts.count == 2, let fraction = Double("0." + parts[1]) else { return base }
        return base.addingTimeInterval(fraction)
    }

    static func formatDateTime(_ date: Date) -> String {
        localDateTimeFormatter.string(from: date)
    }

    private static let localDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter
    }()
}

// MARK: - 날짜만 (LocalDate)

/// 시각 없는 날짜. JSON에서는 "yyyy-MM-dd" 문자열입니다.
nonisolated struct DateOnly: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// 한국 시간 기준으로 그 순간이 속한 날짜
    init(_ date: Date, timeZone: TimeZone = APIDateCoding.timeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    init?(string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let value = DateOnly(string: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "날짜 형식을 읽을 수 없어요: \(text)")
        }
        self = value
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }

    /// "2026-12-19"
    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// 그날 0시(한국 시간)의 `Date`. 날짜 계산·표시용
    func startOfDay(timeZone: TimeZone = APIDateCoding.timeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    static func < (lhs: DateOnly, rhs: DateOnly) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}
