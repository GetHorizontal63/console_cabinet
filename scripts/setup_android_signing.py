#!/usr/bin/env python3
"""
One-time setup: give Console Cabinet's Android builds a permanent signing key.

Android only installs an update over an app signed with the same key. Until
this is done, every GitHub Actions build signs the APK with a new throwaway
debug key, so each release conflicts with the one installed and has to be
uninstalled first. Run this once:

    python scripts/setup_android_signing.py

It creates a release keystore OUTSIDE the repository (default
~/.console_cabinet/upload-keystore.jks, with random passwords saved next to
it), then stores it in the repository's GitHub Actions secrets with the
GitHub CLI (gh). Back the keystore folder up: losing it means users have to
reinstall once more.

Needs keytool (comes with any JDK, e.g. Android Studio's jbr folder) and gh,
signed in to an account that can edit the repository's secrets.

Options:
    --repo OWNER/NAME     repository (default GetHorizontal63/console_cabinet)
    --dir PATH            where to keep the keystore (default ~/.console_cabinet)
    --no-upload           only create the keystore; set the secrets yourself
"""

import argparse
import base64
import os
import secrets
import shutil
import subprocess
import sys
from pathlib import Path

ALIAS = "upload"


def find_keytool() -> str | None:
    found = shutil.which("keytool")
    if found:
        return found
    exe = "keytool.exe" if os.name == "nt" else "keytool"
    roots = [os.environ.get("JAVA_HOME", "")]
    if os.name == "nt":
        pf = os.environ.get("ProgramFiles", r"C:\Program Files")
        roots += [
            rf"{pf}\Android\Android Studio\jbr",
            rf"{pf}\Android\Android Studio\jre",
            *[str(p) for p in Path(pf, "Java").glob("*")],
            *[str(p) for p in Path(pf, "Eclipse Adoptium").glob("*")],
            *[str(p) for p in Path(pf, "Microsoft").glob("jdk*")],
        ]
    else:
        roots += ["/Applications/Android Studio.app/Contents/jbr/Contents/Home", "/usr/lib/jvm/default-java"]
    for r in roots:
        if r and Path(r, "bin", exe).is_file():
            return str(Path(r, "bin", exe))
    return None


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--repo", default="GetHorizontal63/console_cabinet")
    ap.add_argument("--dir", default=str(Path.home() / ".console_cabinet"))
    ap.add_argument("--no-upload", action="store_true")
    args = ap.parse_args()

    folder = Path(args.dir).expanduser()
    keystore = folder / "upload-keystore.jks"
    pw_file = folder / "upload-keystore.password"
    folder.mkdir(parents=True, exist_ok=True)

    if keystore.exists():
        if not pw_file.exists():
            sys.exit(f"{keystore} exists but {pw_file} doesn't; can't reuse it without its password.")
        password = pw_file.read_text(encoding="utf-8").strip()
        print(f"Using the existing keystore {keystore}")
    else:
        keytool = find_keytool()
        if not keytool:
            sys.exit("keytool not found. Install a JDK (or Android Studio) or set JAVA_HOME, then run this again.")
        password = secrets.token_urlsafe(24)
        subprocess.run([
            keytool, "-genkeypair", "-v",
            "-keystore", str(keystore),
            "-storetype", "PKCS12",
            "-alias", ALIAS,
            "-keyalg", "RSA", "-keysize", "4096",
            "-validity", "36500",
            "-storepass", password, "-keypass", password,
            "-dname", "CN=Console Cabinet, O=Console Cabinet contributors",
        ], check=True)
        pw_file.write_text(password + "\n", encoding="utf-8")
        print(f"Created {keystore}\nPassword saved in {pw_file}. Back up this folder.")

    if args.no_upload:
        print("\nSet these GitHub Actions secrets yourself:\n"
              "  ANDROID_KEYSTORE_BASE64  (base64 of the .jks file)\n"
              f"  ANDROID_KEYSTORE_PASSWORD / ANDROID_KEY_PASSWORD  (from {pw_file.name})\n"
              f"  ANDROID_KEY_ALIAS  = {ALIAS}")
        return 0

    gh = shutil.which("gh")
    if not gh:
        sys.exit("GitHub CLI (gh) not found. Install it, or rerun with --no-upload and set the secrets by hand.")
    values = {
        "ANDROID_KEYSTORE_BASE64": base64.b64encode(keystore.read_bytes()).decode("ascii"),
        "ANDROID_KEYSTORE_PASSWORD": password,
        "ANDROID_KEY_PASSWORD": password,
        "ANDROID_KEY_ALIAS": ALIAS,
    }
    for name, value in values.items():
        subprocess.run([gh, "secret", "set", name, "--repo", args.repo], input=value.encode(), check=True)
        print(f"  set {name}")
    print("\nDone. Builds from now on share one key, so the app updates in place.\n"
          "Copies installed before this were signed with a throwaway key: uninstall that copy once,\n"
          "install the next release, and every update after it installs over the top.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
