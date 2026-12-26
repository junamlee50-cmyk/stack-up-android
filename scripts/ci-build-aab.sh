#!/usr/bin/env bash
# 스택 업! 원터치 쌓기 — GitHub Actions(ubuntu-latest)용 Android AAB 빌드 스크립트.
#
# 워크플로(.github/workflows/build-aab.yml)는 Node 24 / JDK 21 설정 후 이 스크립트만 호출한다.
# SDK 준비 · Capacitor 플랫폼 생성 · 프로젝트 패치 · bundleRelease · 산출물 검증을 모두 여기서 처리하므로
# 빌드 로직 수정은 저장소 코드 push만으로 반영할 수 있다.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

export ANDROID_KEYSTORE_BASE64="${ANDROID_KEYSTORE_BASE64:-}"
export ANDROID_KEYSTORE_PASSWORD="${ANDROID_KEYSTORE_PASSWORD:-}"
export ANDROID_KEY_ALIAS="${ANDROID_KEY_ALIAS:-}"
export ANDROID_KEY_PASSWORD="${ANDROID_KEY_PASSWORD:-}"

echo "== Environment =="
node --version
java -version 2>&1 | head -n 3
echo "ANDROID_HOME=${ANDROID_HOME:-}"
echo "ANDROID_SDK_ROOT=${ANDROID_SDK_ROOT:-}"

# ---- 1. Android SDK: 러너에 사전 설치된 SDK 사용 -------------------------------
# (android-actions/setup-android@v3는 cmdline-tools 16에서 제거된 'tools' 패키지를
#  설치하려다 실패하므로 사용하지 않는다.)
SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/usr/local/lib/android/sdk}}"
if [ ! -d "$SDK_ROOT" ]; then
  SDK_ROOT="/usr/local/lib/android/sdk"
fi
if [ ! -d "$SDK_ROOT" ]; then
  echo "Android SDK root not found" >&2
  exit 1
fi
export ANDROID_HOME="$SDK_ROOT"
export ANDROID_SDK_ROOT="$SDK_ROOT"
echo "Using SDK_ROOT=$SDK_ROOT"
if [ -n "${GITHUB_ENV:-}" ]; then
  {
    echo "ANDROID_HOME=$SDK_ROOT"
    echo "ANDROID_SDK_ROOT=$SDK_ROOT"
  } >> "$GITHUB_ENV"
fi

SDKMGR="$(find "$SDK_ROOT/cmdline-tools" -maxdepth 3 -type f -name sdkmanager 2>/dev/null | sort -V | tail -n1 || true)"
if [ -z "$SDKMGR" ]; then
  echo "sdkmanager not found under $SDK_ROOT/cmdline-tools" >&2
  exit 1
fi
SDKMGR_DIR="$(dirname "$SDKMGR")"
echo "SDKMGR=$SDKMGR"
export PATH="$SDKMGR_DIR:$PATH"
if [ -n "${GITHUB_PATH:-}" ]; then
  echo "$SDKMGR_DIR" >> "$GITHUB_PATH"
fi

yes | "$SDKMGR" --licenses > /dev/null 2>&1 || true

# ---- 2. npm 설치 + Capacitor Android 플랫폼 생성 --------------------------------
npm install --no-audit --no-fund
npx cap add android

# ---- 3. 템플릿이 요구하는 SDK 플랫폼 설치 ---------------------------------------
SDK_VER="$(grep -oE 'compileSdkVersion[[:space:]]*=[[:space:]]*[0-9]+' android/variables.gradle | grep -oE '[0-9]+' | head -n1)"
if [ -z "$SDK_VER" ]; then
  echo "compileSdkVersion not found in android/variables.gradle" >&2
  exit 1
fi
echo "compileSdkVersion = $SDK_VER"
# Android 17(API 37)부터 SDK 플랫폼이 마이너 버전 패키지(platforms;android-37.0 등)로만 배포된다.
# 정확한 버전 패키지를 먼저 시도하고, 없으면 마이너 0(android-<ver>.0) 패키지를 설치한다.
LOGDIR="${RUNNER_TEMP:-/tmp}"
mkdir -p "$LOGDIR"
INSTALL_LOG="$LOGDIR/sdk-platform-install.log"
PLATFORM_PKG=""
for pkg in "platforms;android-${SDK_VER}" "platforms;android-${SDK_VER}.0"; do
  echo "Trying $pkg ..."
  if "$SDKMGR" "$pkg" > "$INSTALL_LOG" 2>&1; then
    PLATFORM_PKG="$pkg"
    break
  fi
  tail -n 2 "$INSTALL_LOG" || true
done
if [ -z "$PLATFORM_PKG" ]; then
  echo "Could not install a platform for compileSdk ${SDK_VER}. Available platform packages:" >&2
  "$SDKMGR" --list 2>/dev/null | grep -E 'platforms;android-3[0-9]' | tail -n 20 >&2 || true
  exit 1
fi
echo "Installed platform package: $PLATFORM_PKG"
# build-tools(예: 37.0.0)는 실패해도 AGP가 필요 시 자동 다운로드한다.
"$SDKMGR" "platform-tools" > /dev/null 2>&1 || true
"$SDKMGR" "build-tools;${SDK_VER}.0.0" > /dev/null 2>&1 || true
echo "Installed platforms:"
ls "$SDK_ROOT/platforms" | sort -V | tr '\n' ' '
echo

# ---- 4. 웹 자산 동기화 + 프로젝트 패치 (권한/버전/서명/아이콘) --------------------
npx cap sync android
python3 scripts/patch-android.py

# ---- 5. release AAB 빌드 --------------------------------------------------------
( cd android && chmod +x gradlew && ./gradlew bundleRelease --no-daemon --stacktrace )

# ---- 6. 산출물 검증 -------------------------------------------------------------
OUT_DIR="android/app/build/outputs/bundle/release"
ls -l "$OUT_DIR"
AAB="$(find "$OUT_DIR" -maxdepth 1 -name '*.aab' | head -n1)"
if [ -z "$AAB" ]; then
  echo "No .aab produced in $OUT_DIR" >&2
  exit 1
fi
BYTES="$(stat -c%s "$AAB")"
SHA="$(sha256sum "$AAB" | cut -d' ' -f1)"
echo "AAB: $AAB ($BYTES bytes)"
echo "SHA-256: $SHA"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "### AAB build result"
    echo ""
    echo "- File: \`$AAB\` ($BYTES bytes)"
    echo "- SHA-256: \`$SHA\`"
  } >> "$GITHUB_STEP_SUMMARY"
fi
echo "BUILD_OK"
