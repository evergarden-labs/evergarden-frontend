//
//  DateRelative.swift
//  evergarden
//
//  "방금 전" · "5분 전" · "2시간 전" · "어제" · "6월 10일" · "2025.12.24"
//  알림 · 커뮤니티 글 · 댓글이 같은 규칙으로 보여요
//
import Foundation

extension Date {
    func egRelative(now: Date = .now) -> String {
        let seconds = now.timeIntervalSince(self)
        if seconds < 60 { return "방금 전" }
        if seconds < 3600 { return "\(Int(seconds / 60))분 전" }
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "\(Int(seconds / 3600))시간 전" }
        if calendar.isDateInYesterday(self) { return "어제" }
        let sameYear = calendar.component(.year, from: self) == calendar.component(.year, from: now)
        return formatted(.dateTime.locale(Locale(identifier: "ko_KR"))
            .year(sameYear ? .omitted : .defaultDigits).month(.defaultDigits).day())
    }
}
