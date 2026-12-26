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
| `www/index.html` | 게임 페이지 v2 (순수 `<div>`/CSS, `<canvas>` 0개) — `mini-apps/stack-up-game/index.html` 원본 |
| `www/icon.png` | Play 아이콘 512×512 (`icon-512.png`) |
| `capacitor.config.json` | appId `com.junamlee.stackup`, appName `스택 업!`, webDir `www` |
| `package.json` | Capacitor 9.2.1 (`@capacitor/core`, `@capacitor/android`, `@capacitor/cli`) — CLI가 Node 24 이상 요구 |
| `scripts/patch-android.py` | CI에서 생성된 `android/`에 VIBRATE 권한·세로 고정·versionCode 2/versionName 2.0.0·서명 설정·런처 아이콘을 적용 |
| `android-assets/icons/` | `icon-512.png`으로 만든 런처 아이콘(mdpi~xxxhdpi, 원형, adaptive foreground) + 배경색 |
| `docs/privacy-policy.html` | 개인정보처리방침 (KO/EN, GitHub Pages `/docs`에서 서빙) |
| `docs/index.html` | 앱 안내 + 방침 링크 |
| `.github/workflows/build-aab.yml` | Node 24 + JDK 21 + Android SDK로 `npx cap add android` → 패치 → `./gradlew bundleRelease` → `.aab` Artifact 업로드 |

## 자동 빌드 흐름 (`Build Android AAB`)

1. `push`(main, `www/**` 등 변경) 또는 **Actions 탭 → Run workflow** 수동 실행
2. `npm install` → `npx cap add android` (Capacitor 9 템플릿: compileSdk/targetSdk 37, minSdk 26, Gradle 9.8.2, AGP 9.4.1)
3. 템플릿 `variables.gradle`의 `compileSdkVersion`에 맞는 SDK 플랫폼 설치
4. `npx cap sync android` → `python3 scripts/patch-android.py`
5. `cd android && ./gradlew bundleRelease` → `android/app/build/outputs/bundle/release/app-release.aab`
6. Artifact **`stack-up-release-aab`** 업로드 (보관 30일) — Actions 실행 화면 하단 Artifacts에서 다운로드, 또는 CLI:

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
