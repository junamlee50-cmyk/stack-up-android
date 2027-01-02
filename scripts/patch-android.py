#!/usr/bin/env python3
"""Capacitor 9이 생성한 android/ 프로젝트를 '스택 업! 원터치 쌓기' 배포용으로 패치한다.

- AndroidManifest.xml: VIBRATE 권한 추가, 세로 고정(portrait)
- res/values/strings.xml: 앱 이름 '스택 업!' 확인
- app/build.gradle: versionCode 3 / versionName 2.1.0, 서명 설정
    * ANDROID_KEYSTORE_BASE64 시크릿이 있으면 → upload keystore로 release 서명
    * 없으면 → debug 키로 서명 (CI 검증용 .aab, Play 업로드 전 upload key 등록 필요)
- 런처 아이콘: android-assets/icons/ 의 mipmap·values 리소스로 교체
- gradle.properties: JVM 힙 2048m
"""
import base64
import os
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ANDROID = ROOT / "android"
RES = ANDROID / "app" / "src" / "main" / "res"
MANIFEST = ANDROID / "app" / "src" / "main" / "AndroidManifest.xml"
STRINGS = RES / "values" / "strings.xml"
APP_GRADLE = ANDROID / "app" / "build.gradle"
GRADLE_PROPS = ANDROID / "gradle.properties"
ICON_SRC = ROOT / "android-assets" / "icons"

VERSION_CODE = "3"
VERSION_NAME = "2.1.0"
APP_NAME = "스택 업!"


def fail(msg):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(1)


def patch_manifest():
    s = MANIFEST.read_text(encoding="utf-8")
    if "android.permission.VIBRATE" not in s:
        anchor = '<uses-permission android:name="android.permission.INTERNET" />'
        if anchor not in s:
            fail("INTERNET permission line not found in AndroidManifest.xml")
        s = s.replace(
            anchor,
            anchor + '\n    <uses-permission android:name="android.permission.VIBRATE" />',
            1,
        )
    if 'android:screenOrientation="portrait"' not in s:
        if 'android:name=".MainActivity"' not in s:
            fail("MainActivity not found in AndroidManifest.xml")
        s = s.replace(
            'android:name=".MainActivity"',
            'android:name=".MainActivity"\n            android:screenOrientation="portrait"',
            1,
        )
    MANIFEST.write_text(s, encoding="utf-8")
    print("[ok] AndroidManifest.xml: VIBRATE permission + portrait orientation")


def patch_strings():
    s = STRINGS.read_text(encoding="utf-8")
    s = re.sub(
        r'(<string name="app_name">)[^<]*(</string>)',
        lambda m: m.group(1) + APP_NAME + m.group(2),
        s,
    )
    s = re.sub(
        r'(<string name="title_activity_main">)[^<]*(</string>)',
        lambda m: m.group(1) + APP_NAME + m.group(2),
        s,
    )
    STRINGS.write_text(s, encoding="utf-8")
    print("[ok] strings.xml: app_name = " + APP_NAME)


def patch_gradle():
    s = APP_GRADLE.read_text(encoding="utf-8")
    s = re.sub(r"versionCode\s+\d+", "versionCode " + VERSION_CODE, s, count=1)
    s = re.sub(r'versionName\s+"[^"]*"', 'versionName "' + VERSION_NAME + '"', s, count=1)

    old = """    buildTypes {
        release {
            minifyEnabled true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }"""
    if old not in s:
        fail("Unexpected android/app/build.gradle template (release buildTypes block not found)")

    ks_b64 = os.environ.get("ANDROID_KEYSTORE_BASE64", "").strip()
    if ks_b64:
        for name in ("ANDROID_KEYSTORE_PASSWORD", "ANDROID_KEY_ALIAS", "ANDROID_KEY_PASSWORD"):
            if not os.environ.get(name):
                fail(name + " secret is missing")
        ks_path = ANDROID / "upload-keystore.jks"
        ks_path.write_bytes(base64.b64decode(ks_b64))
        (ANDROID / "key.properties").write_text(
            "storeFile={}\nstorePassword={}\nkeyAlias={}\nkeyPassword={}\n".format(
                ks_path.name,
                os.environ["ANDROID_KEYSTORE_PASSWORD"],
                os.environ["ANDROID_KEY_ALIAS"],
                os.environ["ANDROID_KEY_PASSWORD"],
            ),
            encoding="utf-8",
        )
        new = """    def keyProperties = new Properties()
    def keyPropertiesFile = rootProject.file('key.properties')
    keyPropertiesFile.withInputStream { keyProperties.load(it) }
    signingConfigs {
        release {
            storeFile rootProject.file(keyProperties['storeFile'])
            storePassword keyProperties['storePassword']
            keyAlias keyProperties['keyAlias']
            keyPassword keyProperties['keyPassword']
        }
    }
    buildTypes {
        release {
            minifyEnabled true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
            signingConfig signingConfigs.release
        }
    }"""
        mode = "upload keystore (ANDROID_KEYSTORE_BASE64 secret)"
    else:
        new = """    buildTypes {
        release {
            minifyEnabled true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
            // CI verification fallback: debug key. Add ANDROID_KEYSTORE_* secrets for the Play upload key.
            signingConfig signingConfigs.debug
        }
    }"""
        mode = "debug key (CI verification fallback; add ANDROID_KEYSTORE_* secrets for Play upload)"

    s = s.replace(old, new, 1)
    APP_GRADLE.write_text(s, encoding="utf-8")
    print(
        "[ok] app/build.gradle: versionCode %s / versionName %s / signing = %s"
        % (VERSION_CODE, VERSION_NAME, mode)
    )

    gp = GRADLE_PROPS.read_text(encoding="utf-8") if GRADLE_PROPS.exists() else ""
    if "org.gradle.jvmargs" in gp:
        gp = re.sub(
            r"org\.gradle\.jvmargs=.*",
            "org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8",
            gp,
        )
    else:
        gp += "\norg.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8\n"
    GRADLE_PROPS.write_text(gp, encoding="utf-8")


def copy_icons():
    n = 0
    for p in sorted(ICON_SRC.rglob("*")):
        if p.is_file():
            rel = p.relative_to(ICON_SRC)
            dst = RES / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(p, dst)
            n += 1
    if n == 0:
        fail("no launcher icon assets found in android-assets/icons")
    print("[ok] launcher icons copied: %d files" % n)


def main():
    if not ANDROID.is_dir():
        fail("android/ project not found — run `npx cap add android` first")
    patch_manifest()
    patch_strings()
    patch_gradle()
    copy_icons()
    m = re.search(r'applicationId\s+"([^"]+)"', APP_GRADLE.read_text(encoding="utf-8"))
    print("applicationId = " + (m.group(1) if m else "?"))
    print("PATCH_OK")


if __name__ == "__main__":
    main()
