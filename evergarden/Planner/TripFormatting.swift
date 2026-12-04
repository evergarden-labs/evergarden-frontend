//
//  TripFormatting.swift
//  evergarden
//
//  일정 날짜를 화면 문구로 바꿉니다 (디자인 시안 표기 기준, 한국 시간).
//    기간:  "2026.12.19 – 12.20"   (해가 다르면 "2026.12.31 – 2027.01.02", 하루면 "2025.10.11")
//    길이:  "1박 2일"              (하루면 "당일")
//    D-day: "D-20" / "D-DAY" / "여행 중"
//
import Foundation

nonisolated extension DateOnly {
    /// 오늘 (한국 시간)
    static var today: DateOnly { DateOnly(Date()) }

    /// 다른 날짜까지 며칠 (other가 뒤면 양수)
    func days(until other: DateOnly) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = APIDateCoding.timeZone
        return calendar.dateComponents([.day], from: startOfDay(), to: other.startOfDay()).day ?? 0
    }

    /// "2026.12.19"
    var dotted: String { String(format: "%04d.%02d.%02d", year, month, day) }

    /// "12.19"
    var monthDay: String { String(format: "%02d.%02d", month, day) }
}

nonisolated enum TripFormatting {
    /// "2026.12.19 – 12.20"
    static func period(_ start: DateOnly, _ end: DateOnly) -> String {
        if start == end { return start.dotted }
        if start.year == end.year { return "\(start.dotted) – \(end.monthDay)" }
        return "\(start.dotted) – \(end.dotted)"
    }

    /// "1박 2일" / "당일"
    static func length(_ start: DateOnly, _ end: DateOnly) -> String {
        let days = start.days(until: end) + 1
        return days <= 1 ? "당일" : "\(days - 1)박 \(days)일"
    }

    /// "D-20" / "D-DAY" / "여행 중". 지난 여행이면 nil
    static func dday(start: DateOnly, status: TripStatus, today: DateOnly = .today) -> String? {
        switch status {
        case .past: return nil
        case .ongoing: return "여행 중"
        case .upcoming:
            let left = today.days(until: start)
            return left <= 0 ? "D-DAY" : "D-\(left)"
        }
    }
}
