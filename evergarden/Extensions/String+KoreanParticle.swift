//
//  String+KoreanParticle.swift
//  evergarden
//
//  이름 뒤에 붙는 조사를 받침에 맞춰 골라요 — "동백꽃이" / "양배추가", "부산을" / "제주를", "주목으로" / "양배추로"
//  한글이 아닌 글자로 끝나면 받침이 있는 쪽을 써요
//
import Foundation

extension String {
    /// 마지막 글자의 받침 (한글이 아니면 nil)
    private var lastJongseong: UInt32? {
        guard let last = unicodeScalars.last, (0xAC00...0xD7A3).contains(last.value) else { return nil }
        return (last.value - 0xAC00) % 28
    }

    private var hasBatchim: Bool { lastJongseong.map { $0 != 0 } ?? true }

    /// "동백꽃이" / "양배추가"
    var withSubjectParticle: String { self + (hasBatchim ? "이" : "가") }

    /// "부산을" / "제주를"
    var withObjectParticle: String { self + (hasBatchim ? "을" : "를") }

    /// "주목으로" / "양배추로" (ㄹ 받침도 "로")
    var withDirectionParticle: String {
        let jong = lastJongseong
        return self + (jong == nil || (jong != 0 && jong != 8) ? "으로" : "로")
    }
}
