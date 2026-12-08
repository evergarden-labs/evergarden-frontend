<div align="center">

# 🌱 EverGarden

**여행이 정원이 되는 앱**

다녀온 지역을 인증하면 정원에 식물이 자라고,<br>
여행 계획 · 기록 · 미래의 나에게 쓰는 편지까지 한 곳에 모아요.

<br>

<img src="docs/screenshots/garden.png" width="230" alt="정원">&nbsp;&nbsp;
<img src="docs/screenshots/trip-detail.png" width="230" alt="여행 일정">&nbsp;&nbsp;
<img src="docs/screenshots/capsule-detail.png" width="230" alt="타임캡슐 편지">

<br><br>

![iOS](https://img.shields.io/badge/iOS-26.5+-000000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)
![Backend](https://img.shields.io/badge/Backend-Spring%20Boot-6DB33F?logo=springboot&logoColor=white)

<sub>안드로이드 앱([evergarden-android](https://github.com/evergarden-labs/evergarden-android))도 같은 서버를 쓰고, 화면 · 색 · 글꼴 · 오류 처리를 똑같이 맞춰요.</sub>

</div>

---

## 목차

- [화면 둘러보기](#-화면-둘러보기)
  - [정원](#-정원--garden) · [플래너](#-플래너--planner) · [아카이브](#-아카이브--archive) · [타임캡슐](#-타임캡슐--capsule) · [커뮤니티](#-커뮤니티--community) · [마이](#-마이--my-menu)
- [시작하기](#-시작하기)
- [프로젝트 구조](#-프로젝트-구조)
- [관련 저장소](#-관련-저장소)

---

## 📱 화면 둘러보기

### 🌷 정원 · GARDEN

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/garden.png" width="220" alt="정원"></td>
    <td align="center"><img src="docs/screenshots/travel-map.png" width="220" alt="여행 지도"></td>
    <td align="center"><img src="docs/screenshots/collection.png" width="220" alt="정원 도감"></td>
  </tr>
  <tr>
    <td align="center"><b>나의 정원</b></td>
    <td align="center"><b>여행 지도</b></td>
    <td align="center"><b>정원 도감</b></td>
  </tr>
</table>

- 지금 있는 곳에서 **지역 인증**을 하면 그 지역의 식물이 정원에 심어지고, 다시 인증할수록 자라요.
- **여행 지도**에서 16개 시 · 도 중 어디를 다녀왔는지 한눈에 보고, 지역별 둘러볼 곳을 추천받아요.
- **도감**에는 지역마다 하나씩 있는 식물을 모아요. 아직 안 간 곳은 `???`로 남아 있어요.

### 🗓️ 플래너 · PLANNER

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/planner.png" width="220" alt="여행 플래너"></td>
    <td align="center"><img src="docs/screenshots/trip-detail.png" width="220" alt="여행 일정 상세"></td>
    <td align="center"><img src="docs/screenshots/place-search.png" width="220" alt="장소 검색"></td>
  </tr>
  <tr>
    <td align="center"><b>여행 목록</b></td>
    <td align="center"><b>일정 · 동선 지도</b></td>
    <td align="center"><b>장소 담기</b></td>
  </tr>
</table>

- 여행을 만들면 날짜에 맞춰 **예정 · 여행 중 · 완료**로 알아서 나뉘어요.
- 일차별로 장소를 담으면 지도에 **순서와 이동 거리**가 그려져요.
- 한국관광공사 데이터로 **관광지 · 음식점 · 숙박**을 찾고, **주변 5km 추천**과 **AI 순서 정리**로 동선을 다듬어요.

### 📚 아카이브 · ARCHIVE

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/archive.png" width="220" alt="나의 아카이브"></td>
    <td valign="middle">
      <ul>
        <li>여행 기록을 <b>책 · 폴라로이드 · 앨범 · 스크랩북</b> 네 가지 모양으로 꾸며요.</li>
        <li>여행 일정과 연결하면 날짜별로 페이지가 나뉘어요.</li>
        <li>친구를 초대해 <b>실시간으로 함께 편집</b>할 수 있어요 (WebSocket · STOMP).</li>
        <li>이름이나 여행 기간(예: <code>2026.12</code>)으로 찾아요.</li>
      </ul>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/archive-book.png" width="180" alt="책"></td>
    <td align="center"><img src="docs/screenshots/archive-polaroid.png" width="180" alt="폴라로이드"></td>
    <td align="center"><img src="docs/screenshots/archive-album.png" width="180" alt="앨범"></td>
    <td align="center"><img src="docs/screenshots/archive-scrapbook.png" width="180" alt="스크랩북"></td>
  </tr>
  <tr>
    <td align="center" valign="top"><b>📖 책</b><br><sub>하루가 한 쪽이 되는 여행 일기.<br>사진 아래에 그날의 이야기를<br>손글씨로 적어요.</sub></td>
    <td align="center" valign="top"><b>📸 폴라로이드</b><br><sub>마음에 든 순간을 한 장씩<br>집게로 걸어 두는 사진 벽.<br>한 줄 메모가 함께 걸려요.</sub></td>
    <td align="center" valign="top"><b>🍊 앨범</b><br><sub>여행 일차별로 차곡차곡<br>끼워 넣는 포켓 앨범.<br>친구와 함께 채울 수 있어요.</sub></td>
    <td align="center" valign="top"><b>✂️ 스크랩북</b><br><sub>마스킹테이프로 붙이고<br>스티커로 꾸미는 콜라주.<br>제일 자유로운 모양이에요.</sub></td>
  </tr>
</table>

<sub>예시: 부산 바다 산책 · 서울 벚꽃 산책 · 제주 겨울 귤밭 · 2025 가을 경주</sub>

### 🫙 타임캡슐 · CAPSULE

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/capsule.png" width="220" alt="봉인된 캡슐"></td>
    <td align="center"><img src="docs/screenshots/capsule-opened.png" width="220" alt="열어본 기록"></td>
    <td align="center"><img src="docs/screenshots/capsule-detail.png" width="220" alt="캡슐 편지"></td>
  </tr>
  <tr>
    <td align="center"><b>봉인된 캡슐</b></td>
    <td align="center"><b>열어본 기록</b></td>
    <td align="center"><b>편지 읽기</b></td>
  </tr>
</table>

- **날짜가 되거나 그 장소에 다시 가면** 열리는 편지를 묻어요.
- **미래의 나**에게, 또는 **소중한 사람**에게 보낼 수 있어요. 받는 사람에게는 도착 · 열림 알림이 가요.
- 열어본 편지에는 **답장 캡슐**을 묻을 수 있어요.

### 💬 커뮤니티 · COMMUNITY

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/community.png" width="220" alt="커뮤니티"></td>
    <td align="center"><img src="docs/screenshots/post-detail.png" width="220" alt="게시물"></td>
    <td valign="middle">
      <ul>
        <li>내 여행 코스와 아카이브를 공유해요.</li>
        <li><b>인기 · 최근 30일</b>과 <b>최신</b>, 지역별로 둘러봐요.</li>
        <li>마음에 드는 코스는 <b>내 일정으로 가져오기</b> 한 번이면 내 플래너에 들어와요.</li>
        <li>좋아요 · 댓글 · 신고</li>
      </ul>
    </td>
  </tr>
</table>

### 🧚 마이 · MY MENU

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/mypage.png" width="220" alt="마이 메뉴"></td>
    <td valign="middle">
      <ul>
        <li>기록 · 정원 · 커뮤니티 · 타임캡슐 현황을 한눈에 봐요.</li>
        <li>내 게시물 · 좋아요한 게시물 · 알림 설정</li>
        <li>카카오 · 네이버 · 구글 로그인</li>
        <li>회원 탈퇴는 <b>30일 안에 복구</b>할 수 있어요.</li>
      </ul>
    </td>
  </tr>
</table>

---

## 🚀 시작하기

### 필요한 것

- Xcode 26 이상 (iOS 26.5 이상)
- 백엔드 서버 — 로컬로 띄우거나 운영 서버를 써요 ([evergarden-backend](https://github.com/evergarden-labs/evergarden-backend))

### 1. 소셜 로그인 키 넣기

```bash
cp Config/Secrets.xcconfig.example Config/Secrets.xcconfig
```

`Config/Secrets.xcconfig`에 카카오 · 네이버 · 구글 키를 채워요. 이 파일은 git에 올라가지 않아요.
파일이 없어도 빌드는 되지만, 소셜 로그인은 동작하지 않아요.

### 2. 실행하기

`evergarden.xcodeproj`를 열고 ▶ 실행해요. 패키지(카카오 · 네이버 · 구글 로그인 SDK)는 Xcode가 알아서 받아요.

### 3. 어느 서버에 붙을지

| 실행 방법 | 붙는 서버 |
| --- | --- |
| Xcode ▶ (Debug) | 로컬 백엔드 `http://localhost:8080` |
| Xcode ▶ + 환경 변수 `EG_API_HOST` | 그 주소 (예: `https://evergarden-api.space`) |
| TestFlight · App Store (Release) | 운영 서버 |

운영 서버로 붙으려면 **Edit Scheme › Run › Arguments › Environment Variables**에
`EG_API_HOST` = `https://evergarden-api.space`를 넣어요. 자세한 건 [`APIConfig.swift`](evergarden/Network/APIConfig.swift)에 있어요.

> 로컬 서버와 운영 서버는 로그인 정보가 따로라서, 서버를 바꾸면 한 번 다시 로그인해요.

---

## 🗂️ 프로젝트 구조

```
evergarden/
├── App/            앱 시작 · 로그인 상태 · 탭 전환
├── Network/        API 클라이언트 · 서버 주소 설정
├── Auth/           카카오 · 네이버 · 구글 로그인
├── Garden/         정원 · 지역 인증 · 도감
├── Planner/        여행 · 장소 검색 · 동선
├── Archive/        아카이브 · 실시간 공동 편집
├── TimeCapsule/    타임캡슐
├── Community/      피드 · 게시물 · 댓글
├── MyPage/         프로필 · 통계 · 설정
├── Notification/   알림
├── Views/          화면 (탭별 폴더)
├── Components/     공용 컴포넌트 (하단 탭 바 등)
├── DesignSystem/   색 · 글꼴 · 공용 스타일
├── Models/         공용 모델
├── Extensions/     Swift 확장
├── Resources/      글꼴 등 리소스
└── docs/           API 명세 · 에러 코드 · ERD · 설계 결정 기록
```

설계 문서

- [API 명세](evergarden/docs/evergardenapi.yaml) · [에러 코드](evergarden/docs/error-codes.md) · [ERD](evergarden/docs/erd.md)
- [설계 결정 기록](evergarden/docs/decisions.md) · [실시간 공동 편집](evergarden/docs/realtime-editing.md) · [장소 데이터 동기화](evergarden/docs/place-data-sync.md)

---

## 🔗 관련 저장소

| 저장소 | 설명 |
| --- | --- |
| [evergarden-android](https://github.com/evergarden-labs/evergarden-android) | 안드로이드 앱 (Jetpack Compose) — 같은 화면 · 같은 서버 |
| [evergarden-backend](https://github.com/evergarden-labs/evergarden-backend) | Spring Boot API 서버 · EC2 blue/green 배포 |
| [evergarden-admin](https://github.com/evergarden-labs/evergarden-admin) | 운영자용 관리자 웹 (회원 · 신고 · 콘텐츠 관리) |

---

<div align="center">

📄 [이용약관](legal/terms-of-service.md) · [개인정보 처리방침](legal/privacy-policy.md) · [글꼴 라이선스](licenses/fonts)

<sub>장소 정보: 한국관광공사 · 글꼴: Jua, Gaegu, Noto Sans KR (SIL OFL)</sub>

</div>

<details>
<summary><sub>아카이브 예시 화면에 쓴 사진 출처 (Wikimedia Commons)</sub></summary>

<sub>

- 해운대 해수욕장 — Mobius6, [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Haeundae_Beach_20200522_005.jpg)
- 경복궁 벚꽃 · 경복궁 벚나무 — WorldContributor, [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Cherry_flowers_during_the_cherry_blossom_at_the_Gyeongbokgung_Palace,_South_Korea.jpg) · [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Cherry_trees_at_the_Gyeongbokgung_Palace_with_traditional_dressed_women_in_the_background,_Seoul,_South_Korea.jpg)
- 북촌 한옥마을 (2장) — Basile Morin, [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Bukchon-ro_11-gil_street_with_hanok_houses_and_blue_sky_in_Bukchon_Hanok_Village_Seoul.jpg) · [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Traditional_hanok_houses_at_golden_hour_in_Bukchon_Hanok_Village_in_Seoul.jpg)
- 성산일출봉 · 첨성대 · 월정교 — Bernard Gagnon, [CC0](https://commons.wikimedia.org/wiki/File:Seongsan_Ilchulbong_01.jpg) · [CC0](https://commons.wikimedia.org/wiki/File:Cheomseongdae_Observatory_01.jpg) · [CC0](https://commons.wikimedia.org/wiki/File:Woljeonggyo_Bridge_01.jpg)
- 고기국수 — 신동혁, [CC0](https://commons.wikimedia.org/wiki/File:Gogi-guksu.jpg)
- 제주 귤밭 — Jeju Olle Foundation, [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Jejuolle-route-07(4).jpg)
- 협재 해수욕장 — Lcarrion88, [CC BY-SA 4.0](https://commons.wikimedia.org/wiki/File:Hyeopjae_Beach_Scenery.jpg)
- 보문호 — Grete Howard, [CC BY 3.0](https://commons.wikimedia.org/wiki/File:Korea-Gyeongju-Bomun_Lake_in_autumn-01.jpg)
- 불국사 연못 — Beth Del Vecchio, [CC BY 2.0](https://commons.wikimedia.org/wiki/File:Bulguksa_Lake_scenery.jpg)

</sub>
</details>
