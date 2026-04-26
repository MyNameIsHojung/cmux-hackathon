---
type: plan
status: draft
updated_at: 2026-04-26
---

# 엄마의 잔소리 — 구현 계획

## 1. 개요

macOS 캘린더의 일정을 감시하다가, 예정된 시각에 일정이 미완료 상태로 남아있으면 한국 엄마 페르소나의 잔소리를 음성으로 재생하는 Rust 데몬.

## 2. 핵심 사양

| 항목 | 결정 |
|------|------|
| 언어/런타임 | Rust (tokio async) |
| 캘린더 | macOS EventKit (`objc2-event-kit`) — 읽기 전용 MVP |
| 잔소리 텍스트 | Gemini API (`gemini-2.5-flash`) — 일정 컨텍스트 기반 동적 생성 |
| 음성 합성 | Google Cloud TTS (`ko-KR-Chirp3-HD-Leda` 등) |
| 오디오 재생 | `rodio` |
| 캐시 | `rusqlite` — 생성된 멘트/오디오 파일 경로 저장 |
| 자동 시작 | launchd LaunchAgent plist |
| 인증 | API 키 — `.env` 파일 (gitignore), `dotenvy` 로드 |

## 3. 잔소리 스케줄링

- **1차 발사**: 일정 시작 시각 (정확)
- **반복 간격**: 5~10분 사이 **랜덤** 지터 — "급습" 느낌 핵심
- **종료 조건**: 사용자가 완료 처리 (글로벌 단축키 ⌘⌥D 또는 메뉴바 클릭)
- **단계 에스컬레이션** (지연 시간 기반):
  - `gentle` (시작 시점 ~ +10분): 가벼운 환기
  - `nagging` (+10 ~ +30분): 본격 구박
  - `angry` (+30 ~ +60분): 짜증
  - `explosive` (+60분~): 분노 폭발

## 4. 페르소나 / 톤

- **이름 호칭 없음** — "야 임마", "이 자식아", "이놈의 시키", "야 이놈아" 같은 한국 엄마 구어체
- 일정 내용을 구체적으로 언급 (예: "치과", "회의실 예약")
- 단계별 사전 생성된 5개 변형 풀 → 랜덤 재생으로 단조로움 방지

## 5. 디렉토리 구조

```
cmux-hackathon/
├── .env                  # GOOGLE_API_KEY=...  (gitignore)
├── .gitignore
├── Cargo.toml
├── docs/plans/momNagPlan.md
├── audio_cache/          # 생성된 mp3 (gitignore)
├── data/nag.db           # SQLite (gitignore)
└── src/
    ├── main.rs           # 엔트리 + 데몬 루프
    ├── calendar.rs       # EventKit 어댑터
    ├── persona.rs        # Gemini 프롬프트 템플릿
    ├── nag/
    │   ├── mod.rs
    │   ├── generator.rs  # Gemini 호출
    │   ├── tts.rs        # Google TTS 호출
    │   ├── scheduler.rs  # 5~10분 랜덤 지터
    │   └── player.rs     # rodio 재생
    └── storage.rs        # SQLite 래퍼
```

## 6. 구현 단계

| Phase | 산출물 | 검증 기준 |
|-------|--------|-----------|
| 1 | `calendar.rs` — 오늘 일정 목록 콘솔 출력 | macOS 캘린더 권한 부여 후 일정 조회 성공 |
| 2 | `tts.rs` + `player.rs` — 하드코딩 문장 1개 재생 | 스피커로 한국어 음성 들림 |
| 3 | `generator.rs` — Gemini로 잔소리 5개 생성 | JSON으로 변형 5개 수신 |
| 4 | `scheduler.rs` — 5~10분 랜덤 지터 루프 | 단일 일정에 대해 정상 반복 |
| 5 | 단계 에스컬레이션 + SQLite 캐싱 | 단계별 톤 변화 + 캐시 재사용 |
| 6 | 완료 처리 (단축키 또는 메뉴바) | "했어!" 후 잔소리 중단 |
| 7 | launchd 자동 시작 | 재부팅 후 데몬 동작 |

## 7. 페르소나 프롬프트 (Gemini 입력)

```
역할: 너는 한국의 잔소리 많은 엄마다.
자식의 일정을 잘 알고 있고, 잊거나 미루면 가차없이 구박한다.

[일정 정보]
- 제목: {title}
- 시작: {start_time}
- 장소: {location}
- 메모: {notes}

[현재 상황]
- 시작 후 경과: {minutes_overdue}분
- 단계: {stage}  // gentle | nagging | angry | explosive

[작성 규칙]
1. 호칭은 "야 임마", "이 자식아", "이놈의 시키", "야 이놈아" 등에서 골라 사용. 이름 사용 금지.
2. 일정 제목/장소를 구체적으로 언급할 것.
3. 한 문장 또는 두 문장으로 짧고 입에 착 붙게.
4. 단계가 높아질수록 더 강하고 짜증나는 톤.
5. 같은 표현 반복 금지, {n}개 변형을 만들 것.

[출력 형식]
JSON 배열: ["문장1", "문장2", ...]
```

## 8. 비용 추정 (개인 사용 기준)

- Gemini Flash: 월 ~$1
- TTS Chirp 3 HD: 캐시 활용 시 월 ~$5
- 총 ~$6/월 예상

## 9. 보안 / 운영 메모

- API 키는 `.env`로만 관리, 절대 소스에 하드코딩 금지
- 현재 사용 중인 키는 임시 — 추후 폐기 후 재발급 예정
- 캘린더 접근 권한: 최초 실행 시 시스템 권한 요청 다이얼로그 발생

## 10. 미정 / 추후 결정

- 메뉴바 앱 GUI: Phase 6에서 결정 (`tao` + `tray-icon` 크레이트 후보)
- 출퇴근/이동시간 고려한 사전 알림: v2
- 잔소리 음소거 단축키 (긴급 회의용): v2
