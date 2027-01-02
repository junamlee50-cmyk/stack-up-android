# 스택 업! 원터치 쌓기 — Android AAB 자동 빌드 + 개인정보처리방침

`스택 업! 원터치 쌓기`(패키지 `com.junamlee.stackup`)의 Google Play 출시용 Android App Bundle(`.aab`)을 **GitHub Actions**에서 자동 빌드하고, 개인정보처리방침을 **GitHub Pages**로 무료 호스팅하는 저장소입니다. 비용 0원, 비밀 키·개인정보는 저장소에 커밋하지 않습니다.

## 바로가기

| 항목 | URL |
|---|---|
| GitHub Pages (앱 안내) | https://junamlee50-cmyk.github.io/stack-up-android/ |
| **개인정보처리방침 (Play Console 제출용)** | **https://junamlee50-cmyk.github.io/stack-up-android/privacy-policy.html** |
| Actions 빌드 실행 | https://github.com/junamlee50-cmyk/stack-up-android/actions/workflows/build-aab.yml |
| 저장소 | https://github.com/junamlee50-cmyk/stack-up-android |

## 저장소 구성

| 경로 | 내용 |
|---|---|
| `www/index.html` | 게임 페이지 **v2.1** (순수 `<div>`/CSS, `<canvas>` 0개) — 세계 랭킹 · 내 순위 · 등급 7단계 · 닉네임 · 기록 히스토리 · Supabase 실시간 랭킹 코드 내장(미설정 시 로컬 모드) |
| `www/icon.png` | Play 아이콘 512×512 (`icon-512.png`) |
| `supabase/stack_scores.sql` | 무료 Supabase 세계 랭킹 테이블(`stack_scores`) + RLS + 가드 트리거 — SQL Editor에 붙여넣고 Run (1회, 0원) |
| `capacitor.config.json` | appId `com.junamlee.stackup`, appName `스택 업!`, webDir `www` |
| `package.json` | 버전 2.1.0 · Capacitor 9.2.1 (`@capacitor/core`, `@capacitor/android`, `@capacitor/cli`) — CLI가 Node 24 이상 요구 |
| `scripts/patch-android.py` | CI에서 생성된 `android/`에 VIBRATE 권한·세로 고정·versionCode 3/versionName 2.1.0·서명 설정·런처 아이콘을 적용 |
| `android-assets/icons/` | `icon-512.png`으로 만든 런처 아이콘(mdpi~xxxhdpi, 원형, adaptive foreground) + 배경색 |
| `docs/privacy-policy.html` | 개인정보처리방침 (KO/EN, GitHub Pages `/docs`에서 서빙) |
| `docs/index.html` | 앱 안내 + 방침 링크 |
| `scripts/ci-build-aab.sh` | CI 빌드 본체(SDK 준비 → `npx cap add android` → 패치 → `./gradlew bundleRelease` → 산출물 검증) |
| `.github/workflows/build-aab.yml` | Node 24 + JDK 21 설정 후 `scripts/ci-build-aab.sh` 호출 → `.aab` Artifact 업로드 (워크플로 파일은 GitHub App `workflows` 권한이 없어 웹 편집기로만 수정 가능) |

## 자동 빌드 흐름 (`Build Android AAB`)

1. `push`(main, `www/**`·`scripts/**` 등 변경) 또는 **Actions 탭 → Run workflow** 수동 실행
2. 워크플로는 Node 24 / JDK 21 설정 후 `bash scripts/ci-build-aab.sh` 한 번만 호출합니다. 빌드 로직은 전부 그 스크립트에 있습니다:
   - 러너에 사전 설치된 Android SDK에서 `sdkmanager`를 찾아 라이선스 동의 (`android-actions/setup-android@v3`는 cmdline-tools 16에서 제거된 `tools` 패키지 때문에 실패해서 사용하지 않음)
   - `npm install` → `npx cap add android` (Capacitor 9 템플릿: compileSdk/targetSdk 37, minSdk 26, Gradle 9.8.2, AGP 9.4.1)
   - 템플릿 `variables.gradle`의 `compileSdkVersion`에 맞는 SDK 플랫폼 설치
   - `npx cap sync android` → `python3 scripts/patch-android.py`
   - `cd android && ./gradlew bundleRelease` → `android/app/build/outputs/bundle/release/app-release.aab`
3. Artifact **`stack-up-release-aab`** 업로드 (보관 30일) — Actions 실행 화면 하단 Artifacts에서 다운로드, 또는 CLI:

```bash
gh run download -R junamlee50-cmyk/stack-up-android -n stack-up-release-aab -D ./aab-download
```

## 서명 키 (중요)

- 현재 워크플로는 **upload keystore 시크릿이 없으면 debug 키로 서명**해서 `.aab` 생성 자체를 검증합니다(CI 검증용).
- **Google Play Console 업로드 전에는 upload key로 서명해야 합니다.** 아래 4개 시크릿을 저장소에 등록하면 워크플로가 자동으로 그 키로 서명합니다(코드 수정 불필요):

| 시크릿 | 값 |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | upload keystore 파일의 base64 (`base64 -w0 upload-keystore.jks`) |
| `ANDROID_KEYSTORE_PASSWORD` | keystore 비밀번호 |
| `ANDROID_KEY_ALIAS` | 키 별칭 (예: `stackup`) |
| `ANDROID_KEY_PASSWORD` | 키 비밀번호 |

```bash
gh secret set ANDROID_KEYSTORE_BASE64 -R junamlee50-cmyk/stack-up-android < <(base64 -w0 upload-keystore.jks)
gh secret set ANDROID_KEY_ALIAS -R junamlee50-cmyk/stack-up-android -b stackup
```

키스토어·비밀번호는 저장소에 커밋하지 말고 안전하게 백업하세요(분실 시 Play Console에서 업로드 키 재설정 요청 필요).

## 업데이트할 때

1. `www/index.html` 교체(미니앱 원본과 동일하게)
2. `package.json`의 버전과 `scripts/patch-android.py`의 `VERSION_CODE`/`VERSION_NAME` 올리기
3. main에 push → Actions가 새 `.aab` 빌드·업로드

## 버전 기록

| 버전 | versionCode | 내용 |
|---|---|---|
| 2.0.0 | 2 | 효과음·음소거·진동·콤보 링/파티클·오늘 최고 기록 (Play 내부 테스트 / 비공개 테스트 게시) |
| **2.1.0** | **3** | **세계 랭킹(🏆) · 내 순위 · 등급 7단계(Tier) · 닉네임 · 기록 히스토리 · Supabase 실시간 랭킹 코드 내장(로컬 모드 fallback)** |

## v2.1 세계 랭킹 · 등급

### 등급 7단계 (아이콘 + 영문/한글 병기)

| 등급 | 층수 |
|---|---|
| 🥉 Bronze (브론즈) | 0~9층 |
| 🥈 Silver (실버) | 10~19층 |
| 🥇 Gold (골드) | 20~29층 |
| 💎 Platinum (플래티넘) | 30~44층 |
| 🔮 Diamond (다이아몬드) | 45~64층 |
| 👑 Master (마스터) | 65~89층 |
| 🔥 Grandmaster (그랜드마스터) | 90층+ |

- **플레이 화면 상단**: 현재 등급 배지(`🥈 Silver`) · 등급이 오르면 배지 팝 + `🎉 Silver (실버) 승급!` 토스트
- **게임 오버 화면**: 이번 기록 / 오늘 최고 / 전체 최고 + **현재 등급 · 다음 등급까지 남은 층수 · 진행 바** + `🏆 랭킹 · 내 순위 보기` 버튼
- 왼쪽 위 **🏆 버튼**: 어느 화면에서든 세계 랭킹 모달을 엽니다(플레이 중이면 자동 일시정지).

### 세계 랭킹 모달

- **내 순위 · My Rank**: 실시간 연결 시 `#N` · `전 세계 N명 중 · 상위 P%` · 내 최고 기록 / 로컬 모드에서는 `—` + `로컬 모드 · 내 최고 N층 · 도전 N회`
- **닉네임**: 1~16자, 이 기기에 저장(localStorage `stack_nickname`)
- **내 기록 히스토리**: 최근 30판(최대 12줄 표시) — 층수·등급·시각
- **등급 기준표**: 7단계 + 지금 내 등급 표시
- **동기화 배지**: 로컬 모드 = `Global Sync: Ready (로컬 기록 저장 중)`(호박색) / 연결됨 = `Global Sync: Live · 실시간 세계 랭킹 연결됨`(초록) / 실패 = `Global Sync: Error …`(빨강)
- **가짜 유저·점수는 절대 표시하지 않습니다.** Supabase가 설정되지 않으면 전 세계 목록 자리에 아무 이름도 넣지 않고, 내 기록·등급표·로컬 안내만 보여 줍니다.

### Supabase 실시간 랭킹 켜는 법 (무료 · 0원 · 약 5분)

1. <https://supabase.com> 무료 프로젝트를 만듭니다(1초 판결과 같은 프로젝트를 그대로 써도 됩니다 — 테이블 이름 `stack_scores`라 충돌 없음).
2. **SQL Editor → New query** 에 [`supabase/stack_scores.sql`](supabase/stack_scores.sql) 전체를 붙여넣고 **Run**.
3. **Project Settings → API** 의 두 값을 `www/index.html` 맨 위에 붙여넣습니다(anon public key 만! `service_role` 키 금지):

   ```js
   var SUPABASE_URL = 'https://<프로젝트>.supabase.co';
   var SUPABASE_ANON_KEY = 'eyJhbGciOiJIUzI1NiIs...';
   ```

4. 커밋·push → Actions가 새 `.aab` 빌드. 앱에서 🏆 모달의 배지가 초록색 **`Global Sync: Live`** 로 바뀌면 전 세계 Top 50 · 내 세계 순위(`#N`) · 상위 `%` 가 실시간으로 표시됩니다.

- **동작 방식**: `stack_scores` 한 사람(`player_id`, 익명 UUID v4 · 이 기기에만 저장) 한 줄, 최고 기록만 유지. 순위는 `best_score DESC, best_at ASC`(동점이면 먼저 달성한 사람이 위). 서버 트리거가 **최고 점수 하향을 차단**하고 `best_at` 을 서버 시각으로 기록합니다.
- **한계(솔직히)**: 로그인이 없는 무인증(anon key) 랭킹이라, 악의적인 제3자가 남의 *닉네임*을 바꾸는 것까지는 막지 못합니다. 읽기는 공개이며, 점수는 오르기만 합니다.
- **연결 전 이 빌드**: `SUPABASE_URL`·`SUPABASE_ANON_KEY` 가 비어 있어 네트워크 요청 자체를 하지 않는 로컬 모드로 동작합니다(수집하는 개인정보 없음 — 기존 개인정보처리방침 그대로 유효).
