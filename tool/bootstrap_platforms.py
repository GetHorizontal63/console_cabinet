#!/usr/bin/env python3
"""
Generates the Flutter platform folders (android/, windows/) and applies
Console Cabinet's changes to them. CI runs this before every build; run it
locally once before `flutter run`.

    python tool/bootstrap_platforms.py --platforms android,windows

`flutter create` never overwrites existing files, so this is safe to rerun.
Every patch checks that it applied: if a Flutter template changes shape, the
build fails loudly here instead of producing a broken app.
"""

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ORG = "io.github.gethorizontal63"
PROJECT = "console_cabinet"
APP_NAME = "Console Cabinet"
MIN_SDK = 26  # Android 8.0: per-app "install unknown apps" permission


def fail(msg: str) -> None:
    sys.exit(f"bootstrap_platforms: {msg}")


def patch(path: Path, desc: str, fn) -> None:
    text = path.read_text(encoding="utf-8")
    new = fn(text)
    if new is None:
        fail(f"could not apply '{desc}' to {path.relative_to(ROOT)}; the Flutter template may have changed")
    if new != text:
        path.write_text(new, encoding="utf-8")
        print(f"  patched: {desc}")
    else:
        print(f"  already applied: {desc}")


def sub_once(pattern: str, repl: str, text: str, already: str | None = None, flags=0):
    """Replace exactly one match; return text unchanged if `already` is present, None on no match."""
    if already and already in text:
        return text
    new, n = re.subn(pattern, repl, text, count=1, flags=flags)
    return new if n == 1 else None


def patch_android() -> None:
    manifest = ROOT / "android/app/src/main/AndroidManifest.xml"
    perms = (
        '\n    <uses-permission android:name="android.permission.INTERNET"/>'
        '\n    <!-- Hand downloaded emulator APKs to the system installer -->'
        '\n    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>'
        '\n    <!-- Write ES-DE style ROM folders on shared storage (RomM downloads) -->'
        '\n    <uses-permission android:name="android.permission.MANAGE_EXTERNAL_STORAGE"/>'
        '\n    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" android:maxSdkVersion="32"/>'
        '\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="29"/>'
    )
    patch(manifest, "permissions",
          lambda t: sub_once(r"(<manifest[^>]*>)", lambda m: m.group(1) + perms, t,
                             already="REQUEST_INSTALL_PACKAGES"))
    patch(manifest, "app label",
          lambda t: sub_once(rf'android:label="{PROJECT}"', f'android:label="{APP_NAME}"', t,
                             already=f'android:label="{APP_NAME}"'))
    # Self-hosted RomM servers are often plain http on the LAN.
    patch(manifest, "cleartext + legacy storage",
          lambda t: sub_once(r"<application\b",
                             '<application\n        android:usesCleartextTraffic="true"'
                             '\n        android:requestLegacyExternalStorage="true"', t,
                             already="usesCleartextTraffic"))
    view_https = (
        '\n        <intent>\n            <action android:name="android.intent.action.VIEW"/>'
        '\n            <data android:scheme="https"/>\n        </intent>'
    )
    patch(manifest, "url_launcher query",
          lambda t: (t if 'android:scheme="https"' in t else
                     sub_once(r"<queries>", lambda m: "<queries>" + view_https, t)
                     or sub_once(r"</manifest>", f"    <queries>{view_https}\n    </queries>\n</manifest>", t)))

    # Foreground download service, notifications and install-permission helpers
    # (platform/android/kotlin, see NativeBridge.kt).
    fg_perms = (
        '\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>'
        '\n    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_DATA_SYNC"/>'
        '\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>'
        '\n    <uses-permission android:name="android.permission.WAKE_LOCK"/>'
        '\n    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>'
    )
    patch(manifest, "download service permissions",
          lambda t: sub_once(r"(<manifest[^>]*>)", lambda m: m.group(1) + fg_perms, t,
                             already="FOREGROUND_SERVICE_DATA_SYNC"))
    service = (
        '        <service\n'
        '            android:name=".DownloadService"\n'
        '            android:exported="false"\n'
        '            android:foregroundServiceType="dataSync"/>\n'
        '    </application>'
    )
    patch(manifest, "download service",
          lambda t: sub_once(r"    </application>", lambda m: service, t, already='android:name=".DownloadService"'))

    # Games are handed to emulators as content:// links from our own provider
    # (GameFileProvider in GameLauncher.kt), like ES-DE does.
    provider = (
        '        <provider\n'
        '            android:name=".GameFileProvider"\n'
        '            android:authorities="${applicationId}.games"\n'
        '            android:exported="false"\n'
        '            android:grantUriPermissions="true">\n'
        '            <meta-data\n'
        '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
        '                android:resource="@xml/cc_game_paths"/>\n'
        '        </provider>\n'
        '    </application>'
    )
    patch(manifest, "game file provider",
          lambda t: sub_once(r"    </application>", lambda m: provider, t, already='android:name=".GameFileProvider"'))
    # Android 11+ hides other apps unless asked: without this the app can't
    # see installed emulators (it offers to install ones that are there),
    # list apps to add as emulators, or grant them the game file. ES-DE
    # declares the same permission for the same reason.
    visibility = (
        '\n    <!-- See installed emulators and hand them games, as ES-DE does -->'
        '\n    <uses-permission android:name="android.permission.QUERY_ALL_PACKAGES"/>'
    )
    patch(manifest, "package visibility",
          lambda t: sub_once(r"(<manifest[^>]*>)", lambda m: m.group(1) + visibility, t,
                             already="QUERY_ALL_PACKAGES"))

    # Companion screen on two-screen devices (SecondScreen.kt): its own
    # task on the second display, never in recents.
    companion = (
        '        <activity\n'
        '            android:name=".CompanionActivity"\n'
        '            android:exported="false"\n'
        '            android:theme="@style/LaunchTheme"\n'
        '            android:launchMode="singleInstance"\n'
        f'            android:taskAffinity="{ORG}.{PROJECT}.companion"\n'
        '            android:excludeFromRecents="true"\n'
        '            android:resizeableActivity="true"\n'
        '            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize'
        '|locale|layoutDirection|fontScale|screenLayout|density|uiMode"\n'
        '            android:hardwareAccelerated="true">\n'
        '            <meta-data\n'
        '                android:name="io.flutter.embedding.android.NormalTheme"\n'
        '                android:resource="@style/NormalTheme"/>\n'
        '        </activity>\n'
        '    </application>'
    )
    patch(manifest, "companion activity",
          lambda t: sub_once(r"    </application>", lambda m: companion, t, already='android:name=".CompanionActivity"'))

    xml_dir = ROOT / "android/app/src/main/res/xml"
    xml_dir.mkdir(parents=True, exist_ok=True)
    (xml_dir / "cc_game_paths.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<paths>\n'
        '    <external-path name="storage" path="."/>\n'
        '    <root-path name="root" path="."/>\n'
        '</paths>\n', encoding="utf-8")
    print("  wrote: res/xml/cc_game_paths.xml")

    # Native Kotlin sources: MainActivity (cached engine) replaces the template's.
    kt_src = ROOT / "platform/android/kotlin"
    kt_dest = ROOT / "android/app/src/main/kotlin" / Path(*ORG.split(".")) / PROJECT
    if not kt_dest.is_dir():
        fail(f"{kt_dest.relative_to(ROOT)} not found; flutter create layout changed")
    for src in sorted(kt_src.glob("*.kt")):
        dest = kt_dest / src.name
        if not dest.exists() or dest.read_bytes() != src.read_bytes():
            shutil.copyfile(src, dest)
            print(f"  copied: {src.name}")
        else:
            print(f"  up to date: {src.name}")
    shutil.copyfile(ROOT / "platform/android/proguard-rules.pro", ROOT / "android/app/proguard-rules.pro")
    print("  copied: proguard-rules.pro")

    gradle = ROOT / "android/app/build.gradle.kts"
    if not gradle.exists():
        fail("android/app/build.gradle.kts not found (only the Kotlin DSL template is supported)")
    imports = "import java.io.FileInputStream\nimport java.util.Properties\n\n"
    loader = (
        "// Release signing: CI writes android/key.properties from GitHub Secrets.\n"
        "val keystoreProperties = Properties()\n"
        'val keystorePropertiesFile = rootProject.file("key.properties")\n'
        "if (keystorePropertiesFile.exists()) {\n"
        "    keystoreProperties.load(FileInputStream(keystorePropertiesFile))\n}\n\n"
        "android {"
    )
    # Kotlin DSL allows only imports before plugins {}, so the loader goes before android {}.
    patch(gradle, "signing imports",
          lambda t: t if "import java.util.Properties" in t else imports + t)
    patch(gradle, "keystore loader",
          lambda t: sub_once(r"^android \{", lambda m: loader, t,
                             already="val keystorePropertiesFile", flags=re.M))
    signing = (
        "    signingConfigs {\n"
        "        if (keystorePropertiesFile.exists()) {\n"
        '            create("release") {\n'
        '                keyAlias = keystoreProperties["keyAlias"] as String\n'
        '                keyPassword = keystoreProperties["keyPassword"] as String\n'
        '                storeFile = file(keystoreProperties["storeFile"] as String)\n'
        '                storePassword = keystoreProperties["storePassword"] as String\n'
        "            }\n        }\n    }\n\n    buildTypes {"
    )
    patch(gradle, "signing config",
          lambda t: sub_once(r"    buildTypes \{", lambda m: signing, t, already="signingConfigs {"))
    patch(gradle, "release signing",
          lambda t: sub_once(r'signingConfig = signingConfigs\.getByName\("debug"\)',
                             'signingConfig = if (keystorePropertiesFile.exists()) '
                             'signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
                             t, already='getByName("release")'))
    patch(gradle, f"minSdk {MIN_SDK}",
          lambda t: sub_once(r"minSdk = flutter\.minSdkVersion", f"minSdk = {MIN_SDK}", t,
                             already=f"minSdk = {MIN_SDK}"))
    deps = (
        "\ndependencies {\n"
        "    // .zip and .7z extraction for RomM downloads (Extractor.kt)\n"
        '    implementation("org.apache.commons:commons-compress:1.27.1")\n'
        '    implementation("org.tukaani:xz:1.10")\n'
        "}\n"
    )
    patch(gradle, "archive libraries",
          lambda t: t if "commons-compress" in t else t.rstrip("\n") + "\n" + deps)
    patch(gradle, "androidx.core (FileProvider)",
          lambda t: t if "androidx.core:core" in t else
          sub_once(r"\ndependencies \{\n", lambda m: m.group(0) + '    implementation("androidx.core:core:1.13.1")\n', t))


def patch_windows() -> None:
    main_cpp = ROOT / "windows/runner/main.cpp"
    patch(main_cpp, "window title",
          lambda t: sub_once(rf'L"{PROJECT}"', f'L"{APP_NAME}"', t, already=f'L"{APP_NAME}"'))

    # Proper file details (Properties > Details, Task Manager, Defender): the
    # template fills them with the project name and the org id.
    rc = ROOT / "windows/runner/Runner.rc"
    details = {
        "CompanyName": APP_NAME,
        "FileDescription": APP_NAME,
        "ProductName": APP_NAME,
        "LegalCopyright": "Copyright (C) Console Cabinet contributors. GPL-3.0.",
    }

    def set_details(t: str) -> str:
        for key, value in details.items():
            t = re.sub(rf'(VALUE\s+"{key}",\s*)"[^"]*"', lambda m, v=value: f'{m.group(1)}"{v}"', t)
        return t

    if rc.exists():
        patch(rc, "file details", set_details)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--platforms", default="android,windows")
    platforms = [p.strip() for p in ap.parse_args().platforms.split(",") if p.strip()]

    flutter = shutil.which("flutter")
    if not flutter:
        fail("flutter not found on PATH")
    widget_test = ROOT / "test/widget_test.dart"
    had_widget_test = widget_test.exists()

    print(f"flutter create ({', '.join(platforms)})")
    subprocess.run([flutter, "create", "--org", ORG, "--project-name", PROJECT,
                    "--platforms", ",".join(platforms), "."], cwd=ROOT, check=True)
    # flutter create adds a counter-app test that doesn't apply to this app.
    if widget_test.exists() and not had_widget_test:
        widget_test.unlink()

    if "android" in platforms:
        print("android:")
        patch_android()
    if "windows" in platforms:
        print("windows:")
        patch_windows()
    print("done")


if __name__ == "__main__":
    main()
