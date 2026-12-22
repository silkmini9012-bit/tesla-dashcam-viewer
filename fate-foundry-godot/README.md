# 운명의 주조장 — Godot 4.8

슬롯 타이밍 주조 로그라이트. 폰 세로 한 손 조작 (조이스틱 + 주조/대시 버튼 2개).

## 실행
- 에디터: Godot 4.8로 이 폴더 열기 → 실행 (뷰포트 390x844)
- 웹 빌드: `../build-web/index.html` (정적 호스팅, 단일 스레드라 COOP/COEP 불필요)
- APK: `.github/workflows/build-apk.yml` 수동 실행 → FateFoundry-2.apk 아티팩트
  (저장소 루트가 이 프로젝트 폴더여야 함. 승인/푸시는 별도)

## 구조
- `scripts/main.gd` 게임 전체 (허브/전투/주조/이벤트/결과, 알림 큐, 저장)
- `scripts/data.gd` 데이터 테이블 (모양/속성/운명/등급/직업/적12/보스4/유물36/패시브16/메타8/업적16/이벤트10/이야기20)
- `scripts/enemy.gd` 적/보스 CharacterBody2D (움직임 패턴, 보스 돌진/탄막/소환/격노파동/광폭화)
- `scripts/projectile.gd` 투사체 Area2D
- `scripts/sim.gd` 밸런스 시뮬레이션 (`godot --headless --path . -s res://scripts/sim.gd`)
- 검증: `-- --shot=title|hub|battle|forge|result --shotpath=...` 스크린샷,
  `-- --shot=autotest` 자동 플레이 80초

## 핵심 규칙
- 주조는 진짜 타이밍 판정: 릴이 목표 칸에 올 때 멈추면 PERFECT
  (온도 70+ / 황금 망치 / 릴 각인 3+ 이면 옆 칸도 PERFECT)
- 운명 도둑질: 처치한 적의 운명 문양이 50% 확률로 운명 릴에 깃듦, 약점 x1.6
- 숙적: 사망 시 최종 무기가 다음 런 5웨이브 보스로 등장 (등급만큼 강화)
- 층 분위기: 깊이별 용암/얼음/폭풍 타일·빛·장애물 교체
- 저장: user://fate_foundry_godot.json (버전 필드 포함), 오프라인 동작
