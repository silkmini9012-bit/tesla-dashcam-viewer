# TeslaCam Viewer

테슬라 대시캠/센트리 영상을 안드로이드 폰에서 직접 재생·편집하는 네이티브 Kotlin 앱.
참고 앱 TDashCam의 기능을 자체 구현한 것으로, 코드/리소스는 전부 새로 작성했다.
광고·결제·라이선스 검사는 없다.

- 패키지: `com.mini.teslacamviewer`
- minSdk 26 / targetSdk 35 / compileSdk 35
- Kotlin + Jetpack Compose (Material3), Media3 ExoPlayer, osmdroid 지도

## 기능

1. **폴더 선택 (SAF)** — 테슬라 USB의 `TeslaCam` 폴더를 선택하면
   `RecentClips / SavedClips / SentryClips`를 재귀 탐색한다. 선택 폴더는 기억된다.
2. **클립 그룹핑** — `YYYY-MM-DD_HH-MM-SS-{front,back,left_repeater,
   right_repeater,left_pillar,right_pillar}.mp4` 패턴으로 같은 시각 클립을 묶고,
   `event.json`이 있으면 이벤트 타입(센트리/사고 등)·도시를 배지로 표시한다.
3. **목록** — 날짜별 그룹, 전방 썸네일, 이벤트 배지.
4. **그리드 재생** — 최대 6채널 동시 재생, 마스터(전방) 기준 동기화/드리프트 보정,
   재생·일시정지, 시크바, 0.5/1/2/4배속, 채널 탭 확대,
   레이아웃 4종 (3×2 / 2×2 / 전방 중심 / 전·후방).
5. **SEI 텔레메트리** — H.264 SEI에 내장된 protobuf(`SeiMetadata`)를 디코딩해
   속도/기어/오토파일럿/방향지시등/브레이크/GPS/방향을 오버레이로 표시.
   포맷 근거: Tesla 공식 dashcam 저장소의 `dashcam.proto`.
   SEI는 최근 펌웨어(2025.44.25+, HW3+) 클립에만 기록되며, 없으면 오버레이가 숨겨진다.
6. **지도** — osmdroid(OpenStreetMap)로 이동 경로와 현재 위치 표시. API 키 불필요.
7. **내보내기** (포그라운드 서비스, 진행률 알림, `Movies/TeslaCamViewer`에 저장)
   - 그리드 합성: MediaCodec + OpenGL ES 합성, 타임스탬프·속도 오버레이 포함 (1920×1080, 무음)
   - 채널 병합: 같은 채널 연속 클립을 재인코딩 없이 이어 붙이기
8. **설정** — 속도 단위(km/h·mph), 다크 테마, 기본 레이아웃.

## 빌드

JDK 17 필요.

```bash
./gradlew assembleDebug
# 결과: app/build/outputs/apk/debug/app-debug.apk
```

GitHub Actions 워크플로(`.github/workflows/android.yml`)가 push 시
디버그 APK를 빌드해 아티팩트로 올린다.

## 구조

```
app/src/main/java/com/mini/teslacamviewer/
├─ MainActivity.kt / TeslaCamApp.kt
├─ data/      Models, ClipScanner(SAF 스캔·event.json), Settings
├─ sei/       SeiParser (SEI NAL 탐색 + protobuf 수동 디코딩)
├─ ui/        App(내비게이션), ClipListScreen, PlayerScreen, MapView, SettingsScreen
└─ export/    ExportService, MergeExporter, GridExporter(GL 합성), ExportCommon
```

## 알려진 한계

- 그리드 내보내기는 오디오를 포함하지 않는다 (테슬라 클립은 일반적으로 무음).
- 채널 병합은 코덱 파라미터가 같은 클립끼리만 정상 동작한다.
- SEI가 없는 구형 클립에서는 속도/GPS 오버레이와 지도가 표시되지 않는다.
- 로컬 Android SDK 없이 작성되어 첫 CI 빌드에서 컴파일 오류가 나올 수 있다.
