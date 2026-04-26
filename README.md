# 엄마의 잔소리 (MomNag)

> **AI가 만드는 디지털 한국 엄마. 캘린더 알림이 못하는 일을 합니다.**

평균 사용자는 캘린더 푸시를 **73%** dismiss 합니다. 무미건조하기 때문이죠.
한국 엄마가 잔소리하면 어떨까요? "**야 임마, 치과 시간 지났는데 뭐 하고 있어!?**"

3개 멀티모달 AI 모델(Gemini 3 Flash + Gemini 3.1 TTS + Nano Banana)이
오케스트레이션되어 정서적 정체성을 가진 잔소리 페르소나를 만듭니다.

📄 자세한 비즈니스/시장 분석은 [docs/PITCH.md](docs/PITCH.md), [docs/BUSINESS.md](docs/BUSINESS.md), [docs/DEMO.md](docs/DEMO.md) 참고.

---

## 핵심

- 🍌 **Nano Banana** (`gemini-2.5-flash-image`) 로 24종 페르소나 이미지 생성
- 🗣 **Gemini 3.1 Flash TTS** (`gemini-3.1-flash-tts-preview`) 로 한국어 음성 합성
- 🤖 **Gemini 3 Flash** (`gemini-3-flash-preview`) 로 일정 컨텍스트 기반 잔소리 텍스트 생성
- 📅 **macOS EventKit** 으로 캘린더 일정 읽기
- 🦀 **Rust 데몬** + **Swift 메뉴바 UI** 분리 아키텍처
- 🚀 **launchd LaunchAgent** 자동 시작

## 설치 (3가지 방법)

### 1. DMG (권장)

```bash
open dist/MomNag-Installer.dmg
# MomNag.app 을 Applications 폴더로 드래그
# /Applications/MomNag.app 더블클릭
```

### 2. install.sh

```bash
./install.sh
# /Applications/MomNag.app 자동 복사 + 실행
```

### 3. .app 직접 실행

```bash
open dist/MomNag.app
```

### 첫 실행 시

1. **Google AI API 키 입력 다이얼로그** → [aistudio.google.com/apikey](https://aistudio.google.com/apikey) 에서 발급한 키 입력
2. **LaunchAgent 자동 등록** + 데몬 시작
3. **캘린더 권한 다이얼로그** → "허용" 클릭
4. 메뉴바 우측 상단에 엄마 아이콘 등장 ✨

## 기능 한눈에

### 🎯 잔소리 핵심

| 기능 | 동작 |
|------|------|
| **단계 에스컬레이션** | 😐 가볍게 → 😒 잔소리 → 😡 짜증 → 🤬 폭발 (시간 임계 조절 가능) |
| **랜덤 지터** | 미완료 시 5~10분 사이 랜덤 간격으로 "급습" |
| **단계별 볼륨 자동 조정** | 단계 올라갈수록 음량 ↑ |
| **단계별 톤 지시어** | TTS prompt에 "화가 잔뜩 나서 갈구듯이 말해" 등 자연어 지시 → 음성에 감정 반영 |
| **에스컬레이션 임계 조절** | 설정 윈도우에서 분 단위 스테퍼 |
| **음성 캐싱** | 단계별 5종 미리 생성 → 재생 지연 0초 |

### 🎭 페르소나 4종 (Nano Banana 이미지 + Gemini TTS 음성)

| 페르소나 | 톤 가이드 | TTS 음성 (Gemini 3.1) |
|---------|----------|----------------------|
| 엄마 (mom) | 잔소리 많은 엄마 | **Pulcherrima** (Forward) |
| 아빠 (dad) | 무뚝뚝하지만 폭발하는 아빠 | **Algenib** (Gravelly) |
| 할머니 (grandma) | 정 많고 다 안다는 듯한 할머니 | **Gacrux** (Mature) |
| 누나 (sister) | 거침없이 갈구는 누나 | **Leda** (Youthful) |

각 페르소나별: tray 아이콘 + 4단계 표정 + 칭찬 표정 = **24종 이미지**

추가로 단계별 자연어 톤 지시어가 prepend되어 같은 텍스트도 단계마다 다른 감정으로 합성됩니다:
- gentle: "약간 한숨 섞인 어조로 부드럽게 재촉"
- nagging: "한심하다는 듯이 짜증나는 잔소리 톤"
- angry: "화가 잔뜩 나서 큰 목소리로 갈구듯이"
- explosive: "완전히 분노 폭발한 상태로 소리지르듯 빠르고 격하게"

### 📊 통계 / 회고

- **📊 통계** — 단계별 횟수, 출처별, 자주 까먹은 일정 TOP 5
- **📜 히스토리** — 최근 100회 잔소리 다시 읽기
- **🏆 명예의 전당** — 가장 많이 사용된 잔소리 TOP 10

### ⏲ 자체 정기 잔소리 (캘린더 무관)

- 🍅 포모도로 (25분 작업 후)
- 💧 물 마시기 (1시간마다)
- 🪑 자세 (30분마다)
- 😴 수면 (지정 시각)

### 🎉 칭찬 모드

"✓ 했어!" 클릭 시 → Gemini가 페르소나 톤으로 칭찬 텍스트 생성 + 음성 + 칭찬 이미지 팝업

### 🔇 음소거 / ⏰ Snooze

- 메뉴바 토글 음소거
- 팝업 +5/+10/+30분 Snooze 버튼
- 메뉴 5/10/30/60분 Snooze + 해제

### 🎨 UX

- **글로벌 단축키 ⌘⌥D** — 어디서든 "했어!"
- **팝업 위치 5종** — 우상/좌상/우하/좌하/중앙
- **잔소리 평가 👍/👎** — `ratings.jsonl` 기록
- **📋 복사 + 📤 공유** — NSSharingServicePicker
- **다크모드** — 시스템 색상 자동 대응
- **⌘C/⌘V/⌘A** 단축키 동작

### 🤝 외부 연동

- **Slack/Discord 웹훅** — 잔소리 발사 시 메시지 POST

### ⚙️ 설정 윈도우

- 단계 전환 임계 (분)
- 단계별 볼륨 (슬라이더)
- 팝업 위치 (드롭다운)
- Slack 웹훅 URL
- 커스텀 톤 가이드 (예: "사투리 써")
- 칭찬 모드 토글

## 아키텍처

```
┌─────────────────────────────────────────────────┐
│  /Applications/MomNag.app                       │
│  ├ Contents/MacOS/MomNag                        │  ← Swift 메뉴바 UI
│  └ Contents/Resources/                          │
│    ├ mom-nag                                    │  ← Rust 데몬
│    ├ cal_reader                                 │  ← Swift 캘린더 리더
│    └ assets/ (24 PNG)                           │  ← Nano Banana 이미지
└─────────────────────────────────────────────────┘
                     ↓ launchd
┌─────────────────────────────────────────────────┐
│  Rust 데몬 (백그라운드)                          │
│  ├ 30초마다 캘린더 폴링                          │
│  ├ 미완료 일정 → 단계 판정                        │
│  ├ Gemini 텍스트 생성 + TTS 합성 + rodio 재생    │
│  ├ 자체 정기 잔소리 (포모도로/물/자세/수면)        │
│  └ events.jsonl에 기록                          │
└─────────────────────────────────────────────────┘
                     ↑ events.jsonl tail
┌─────────────────────────────────────────────────┐
│  Swift UI (메뉴바)                              │
│  ├ NSStatusItem 아이콘 (페르소나별)              │
│  ├ events.jsonl 폴링 → 팝업 표시                │
│  ├ 메뉴 (페르소나/Snooze/통계/명예의 전당 등)     │
│  └ 설정 윈도우 (스크롤 가능, 한글 라벨)            │
└─────────────────────────────────────────────────┘
```

## 사용자 데이터

```
~/Library/Application Support/MomNag/
├── .env                  GOOGLE_API_KEY
├── settings.json         사용자 설정
├── nag.db                SQLite (잔소리 캐시 + 완료 상태)
├── audio_cache/          mp3 파일들
├── praise_cache/         칭찬 mp3
├── events.jsonl          잔소리 발사 이벤트 로그
├── ratings.jsonl         평가 기록
├── momnag.out.log        데몬 stdout
└── momnag.err.log        데몬 stderr
```

## CLI 명령

```bash
mom-nag run                # 데몬 실행 (launchd가 처리)
mom-nag list               # 오늘 일정 목록
mom-nag done               # 가장 최근 미완료 1개 마킹 + 칭찬 발사
mom-nag done <ID> [title]  # 특정 일정 완료 (UI 팝업이 호출)
mom-nag done --all         # 12시간 내 미완료 전체 일괄 마킹
mom-nag undone <ID>        # 완료 해제 → 잔소리 재개
mom-nag completed          # 완료 처리된 일정 JSON 목록
mom-nag ack-self <kind>    # 자체 정기 잔소리 다음 사이클 리셋
mom-nag hall               # 명예의 전당 (used_count 기준)
mom-nag test-nag           # 테스트 잔소리 1회 (events.jsonl에 기록)
mom-nag test               # TTS 음성 단독 테스트
mom-nag test-cal           # 캘린더 읽기 결과 JSON
```

## 개발 빌드

### 사전 요구사항

- Rust 1.94+ (cargo)
- Swift / Xcode CLT
- Google AI API 키 (`.env`에 `GOOGLE_API_KEY=...`)

### 빌드 + 패키징

```bash
./make_release.sh        # dist/MomNag.app 생성
./make_dmg.sh            # dist/MomNag-Installer.dmg 생성
./scripts/gen_images.sh  # Nano Banana로 이미지 24종 (이미 있으면 skip)
```

### 디렉토리 구조

```
cmux-hackathon/
├── Cargo.toml
├── src/
│   ├── main.rs           CLI 엔트리
│   ├── config.rs         경로/환경변수
│   ├── settings.rs       settings.json 로드/저장
│   ├── persona.rs        페르소나별 프롬프트/음성
│   ├── calendar.rs       cal_reader 호출
│   ├── storage.rs        SQLite
│   └── nag/
│       ├── generator.rs  Gemini 텍스트 생성
│       ├── tts.rs        Gemini TTS (PCM→WAV)
│       ├── player.rs     rodio 재생 (볼륨 지원)
│       ├── praise.rs     칭찬 모드
│       └── scheduler.rs  스케줄러 + 자체 정기 잔소리
├── swift-cal/
│   ├── cal_reader.swift  EventKit 어댑터
│   ├── MomNagUI.swift    메뉴바/팝업/설정 UI
│   ├── Info.plist        cal_reader 권한 설명
│   └── MomNagUI-Info.plist
├── assets/               24종 PNG (Nano Banana 생성)
├── launchd/
│   ├── com.hojung.momnag.plist.template
│   ├── install.sh        dev용 LaunchAgent 등록
│   └── uninstall.sh
├── scripts/
│   ├── gen_images.sh     Nano Banana 이미지 생성
│   └── done.sh           단축키용 done 호출
├── docs/
│   ├── PITCH.md          비즈니스 피칭 (문제·시장·ICP·인사이트)
│   ├── BUSINESS.md       가격·단위경제·GTM·Moat·KPI
│   ├── DEMO.md           30초/90초/4분 데모 스크립트
│   ├── index.md
│   └── plans/momNagPlan.md
└── dist/
    ├── MomNag.app        ← 배포용 .app (자체 포함)
    └── MomNag-Installer.dmg ← 배포용 DMG
```

## 비용 추정 (개인 사용)

- Gemini 3 Flash (텍스트): ~$1/월
- Gemini 3.1 Flash TTS Preview: ~$3/월
- Nano Banana 이미지: 1회성 ~$0.5 (24장)
- **총 월 ~$4** (잔소리 캐시 활용 시)

## 트러블슈팅

| 증상 | 해결 |
|------|------|
| 메뉴바 아이콘 안 보임 | 메뉴바 우측 끝까지 스크롤 (control center 옆) |
| 캘린더 권한 거부 | System Settings → Privacy → Calendars 에서 MomNag 토글 ON |
| TTS 403 PERMISSION_DENIED | Google AI Studio에서 새 API 키 발급, 메뉴 → API 키 재설정 |
| 데몬 멈춤 | 메뉴 → 데몬 재시작 |
| 잔소리 안 멈춤 | 메뉴 → 음소거 OR ⌘⌥D OR 팝업의 "✓ 했어!" |
| 통계/명예의 전당 안 열림 | dev 빌드는 .app Resources에 데몬 바이너리 필요 (dist는 자동 처리) |

## 제거

```bash
./uninstall.sh
# 사용자 데이터 보존:
# rm -rf ~/Library/Application\ Support/MomNag
```

## 라이선스

해커톤 작품 (CMUX × AIM 2026-04-26).

## 미구현 / 향후

- macOS 미리알림 (Reminders.app) 연동 — TCC 권한 추가 필요
- 잔소리 평가 학습 — 👍/👎 누적 데이터를 Gemini 프롬프트에 반영
- iOS 컴패니언 앱
