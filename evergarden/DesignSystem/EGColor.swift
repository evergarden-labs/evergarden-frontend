//
//  EGColor.swift
//  evergarden
//
//  디자인 캔버스(EverGarden 앱 디자인)의 색을 토큰으로 정리한 파일.
//  화면에서는 hex를 직접 쓰지 말고 `Color.EG.xxx`를 씁니다.
//
import SwiftUI

extension Color {
    enum EG {
        // MARK: 바탕 · 표면
        /// 화면 바탕 (픽셀 무늬 아래 깔리는 크림색)
        static let background = Color(hex: "#FBF4E8")
        /// 카드 · 보조 버튼 · 확인창 바탕
        static let surface = Color(hex: "#FFFAF2")
        /// 입력칸 바탕
        static let surfaceInput = Color(hex: "#FFFFFF")
        /// 지도 화면 하늘색 바탕
        static let mapSky = Color(hex: "#8FC4EC")
        /// 한 단계 가라앉은 바탕 (프로필 원, 토스트·배너 묶음 바탕)
        static let surfaceMuted = Color(hex: "#F1E8DB")
        /// 지난 항목 카드, 액션 시트 항목
        static let surfaceSunken = Color(hex: "#F3EADD")

        // MARK: 글자
        /// 제목 · 버튼 글자
        static let textTitle = Color(hex: "#3B2A1E")
        /// 본문
        static let textBody = Color(hex: "#4A3426")
        /// 보조 설명, 날짜, 개수
        static let textSecondary = Color(hex: "#6B5240")
        /// 진한 바탕 위 글자 (토스트, 로고)
        static let textOnDark = Color(hex: "#FFF6E4")

        // MARK: 선
        /// 버튼 테두리와 단단한 그림자, 진한 입력칸 테두리
        static let outline = Color(hex: "#5A3E2B")
        /// 카드 · 배지 테두리 (연한 테두리)
        static let lineSoft = Color(hex: "#E2D3C1")
        /// 기본 입력칸·검색창 테두리
        static let lineMuted = Color(hex: "#DCCBB8")
        /// 목록 구분선
        static let divider = Color(hex: "#EADCCB")
        /// 추천 칩의 점선 테두리
        static let lineDashed = Color(hex: "#A88E76")

        /// 입력칸 안내 글자 (placeholder)
        static let textPlaceholder = Color(hex: "#8C7360")

        // MARK: 버튼 (역할별 바탕색)
        /// 주요 (분홍)
        static let buttonPrimary = Color(hex: "#F4A9A3")
        /// 확인 · 진행 · 만들기 (초록)
        static let buttonConfirm = Color(hex: "#8CC47E")
        static let onButtonConfirm = Color(hex: "#22331C")
        /// 위험 (삭제 등)
        static let buttonDanger = Color(hex: "#E07A72")
        static let onButtonDanger = Color(hex: "#FFFFFF")
        /// 비활성
        static let buttonDisabled = Color(hex: "#E8D9C7")
        static let buttonDisabledLine = Color(hex: "#C9B49B")
        static let onButtonDisabled = Color(hex: "#A8927C")

        // MARK: 브랜드 초록 (링크, 섹션 제목, 성공 칩)
        static let green = Color(hex: "#2F6E55")
        static let greenDeep = Color(hex: "#1F4F3C")
        static let greenTint = Color(hex: "#E3F0DC")
        static let greenText = Color(hex: "#2F5A27")

        // MARK: 상태 배너 (주의 · 진행 · 연결 · 오류)
        static let warningTint = Color(hex: "#FFF1C9")
        static let warningLine = Color(hex: "#C98A2E")
        static let warningText = Color(hex: "#7A4E0E")

        static let successTint = greenTint
        static let successLine = green
        static let successText = greenText

        static let infoTint = Color(hex: "#DDE6F0")
        static let infoLine = Color(hex: "#3E6E8E")
        static let infoText = Color(hex: "#2D4F6A")

        static let errorTint = Color(hex: "#FBE1DD")
        static let errorLine = Color(hex: "#C2554B")
        static let errorText = Color(hex: "#8C1D18")
        /// 입력 오류 문구, 위험 메뉴 글자
        static let errorEmphasis = Color(hex: "#B3261E")
        /// 오류가 난 입력칸 바탕
        static let errorInput = Color(hex: "#FFF6F4")

        // MARK: 남색 장면 (계정 안내 머리, 타임캡슐 밤하늘)
        static let navy = Color(hex: "#2E4F74")
        /// 남색 위 보조 글자
        static let onNavySecondary = Color(hex: "#DCE7F3")

        // MARK: 배지
        /// 알림 개수, D-day
        static let badge = Color(hex: "#C2554B")

        // MARK: 하단 탭 (게임 메뉴 창)
        /// 창 바탕 (크림)
        static let navBackground = Color(hex: "#FFF6E4")
        /// 창 바깥 픽셀 테두리
        static let navBorder = Color(hex: "#3B2A22")
        /// 바깥 테두리 안쪽의 베이지 띠
        static let navInnerBorder = Color(hex: "#E9D3AE")
        /// 고른 탭 글자 · 테두리
        static let navActive = Color(hex: "#2F6B3A")
        static let navActiveBorder = Color(hex: "#5B8C4A")
        /// 고른 탭 바탕 (연두)
        static let navActiveHighlight = Color(hex: "#D8EDC6")
        static let navInactive = Color(hex: "#7B6352")

        // MARK: 토스트 · 딤
        static let toast = Color(hex: "#3B2A1E")
        /// 시트 뒤 어둡게
        static let dim = Color(red: 40 / 255, green: 28 / 255, blue: 20 / 255, opacity: 0.45)
        /// 확인창 뒤 어둡게
        static let dimStrong = Color(red: 40 / 255, green: 28 / 255, blue: 20 / 255, opacity: 0.5)
        /// 축하·결과 카드 뒤 (남색 톤)
        static let dimCelebrate = Color(red: 24 / 255, green: 40 / 255, blue: 60 / 255, opacity: 0.55)
        /// 모달·시트의 흐린 그림자
        static let softShadow = Color(red: 40 / 255, green: 28 / 255, blue: 20 / 255, opacity: 0.18)
    }
}
