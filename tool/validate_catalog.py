#!/usr/bin/env python3
"""
Validates catalog/catalog.json. Runs in CI on every push and pull request.

Enforces the project's hard rules:
  * Every download comes from an allowlisted domain (no ROM, key or BIOS sites).
  * Firmware comes only from the console maker's own servers.
  * User-supplied files (keys, BIOS, dumped firmware) never carry a URL.
  * Every reference between consoles, emulators, firmware and user files resolves.

Usage: python tool/validate_catalog.py [path/to/catalog.json]
"""

import json
import re
import sys
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CATALOG = ROOT / "catalog" / "catalog.json"

# Domains emulator downloads and homepages may point to. Adding one needs a PR
# that explains why it is the project's official source.
EMULATOR_DOMAINS = {
    "github.com",
    "api.github.com",
    "buildbot.libretro.com",
    "www.retroarch.com",
    "dl.dolphin-emu.org",
    "dolphin-emu.org",
    "f-droid.org",
    "git.eden-emu.dev",
    "eden-emu.dev",
    "play.google.com",
    "cemu.info",
    "melonds.kuribo64.net",
    "azahar-emu.org",
    "www.duckstation.org",
    "pcsx2.net",
    "rpcs3.net",
    "www.ppsspp.org",
    "vita3k.org",
    "xemu.app",
    "xenia.jp",
}

# Firmware may only come from the console maker.
FIRMWARE_DOMAIN_SUFFIXES = (
    ".update.playstation.net",
    "www.playstation.com",
    "vita3k.org",  # only allowed as an info "page", checked below
)
FIRMWARE_URL_SUFFIXES = (".update.playstation.net",)

SOURCE_TYPES = {"direct", "github_release", "forgejo_release", "fdroid", "play_store", "page"}
VALIDATORS = {
    "switch_prod_keys", "switch_title_keys", "switch_firmware_dir", "citra_aes_keys",
    "cemu_keys", "ps1_bios", "ps2_bios", "xbox_bios", "xbox_mcpx",
}
# Words that must never appear in an emulator download URL or asset pattern.
FORBIDDEN_IN_SOURCES = re.compile(r"prod\.keys|title\.keys|\bbios\b|scph|\.nca\b|firmware|\brom(s|set)?\b", re.I)

errors: list[str] = []


def err(msg: str) -> None:
    errors.append(msg)


def domain_ok(url: str, allowed: set[str] | tuple[str, ...], suffix: bool = False) -> bool:
    host = (urlparse(url).hostname or "").lower()
    if suffix:
        return any(host == s.lstrip(".") or host.endswith(s) for s in allowed)
    return host in allowed


def check_source(where: str, src: dict) -> None:
    t = src.get("type")
    if t not in SOURCE_TYPES:
        err(f"{where}: unknown source type {t!r}")
        return
    if t in ("direct", "page"):
        url = src.get("url", "")
        if not url.startswith(("https://", "http://")):
            err(f"{where}: missing or invalid url")
        elif not domain_ok(url, EMULATOR_DOMAINS):
            err(f"{where}: domain of {url} is not on the allowlist")
        if FORBIDDEN_IN_SOURCES.search(url):
            err(f"{where}: url looks like a key/BIOS/ROM file: {url}")
    if t in ("github_release", "forgejo_release"):
        if not re.fullmatch(r"[\w.-]+/[\w.-]+", src.get("repo", "")):
            err(f"{where}: repo must be owner/name")
        try:
            re.compile(src.get("asset", ""))
        except re.error as e:
            err(f"{where}: asset regex invalid: {e}")
        if not src.get("asset"):
            err(f"{where}: asset pattern required")
        if FORBIDDEN_IN_SOURCES.search(src.get("asset", "").replace("\\", "")):
            err(f"{where}: asset pattern looks like a key/BIOS/ROM file")
    if t == "forgejo_release" and src.get("host") not in EMULATOR_DOMAINS:
        err(f"{where}: forgejo host {src.get('host')!r} is not on the allowlist")
    if t == "fdroid" and not re.fullmatch(r"[\w.]+", src.get("package", "")):
        err(f"{where}: fdroid source needs a package id")
    if t == "play_store" and not (src.get("package") or src.get("query")):
        err(f"{where}: play_store source needs package or query")


def main() -> int:
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_CATALOG
    try:
        cat = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        print(f"Cannot read {path}: {e}")
        return 1

    if cat.get("schema") != 1:
        err("schema must be 1")

    emulators = cat.get("emulators", {})
    firmware = cat.get("firmware", {})
    user_files = cat.get("user_files", {})

    for eid, emu in emulators.items():
        if not emu.get("name"):
            err(f"emulator {eid}: name required")
        if emu.get("homepage") and not domain_ok(emu["homepage"], EMULATOR_DOMAINS):
            err(f"emulator {eid}: homepage domain not on the allowlist")
        builds = [p for p in ("android", "windows") if p in emu]
        if not builds:
            err(f"emulator {eid}: needs an android or windows build")
        for plat in builds:
            build = emu[plat]
            check_source(f"emulator {eid}.{plat}", build.get("source", {}))
            if plat == "windows":
                st = build.get("source", {}).get("type")
                if st not in ("page", "play_store") and not build.get("exe"):
                    err(f"emulator {eid}.windows: exe pattern required")

    for fid, fw in firmware.items():
        url = fw.get("url", "")
        if not domain_ok(url, FIRMWARE_URL_SUFFIXES, suffix=True):
            err(f"firmware {fid}: url must be on the console maker's own update server, got {url}")
        if fw.get("page") and not domain_ok(fw["page"], FIRMWARE_DOMAIN_SUFFIXES, suffix=True):
            err(f"firmware {fid}: info page domain not allowed")
        for e in fw.get("emulators", []):
            if e not in emulators:
                err(f"firmware {fid}: unknown emulator {e!r}")

    for uid, uf in user_files.items():
        text = json.dumps(uf)
        if re.search(r"https?://", text):
            err(f"user file {uid}: must not contain any URL (keys/BIOS are user-supplied only)")
        if uf.get("validator") not in VALIDATORS:
            err(f"user file {uid}: unknown validator {uf.get('validator')!r}")
        if uf.get("pick") not in ("file", "folder"):
            err(f"user file {uid}: pick must be file or folder")
        for e, tgt in uf.get("targets", {}).items():
            if e not in emulators:
                err(f"user file {uid}: unknown emulator {e!r}")
            wp = tgt.get("windows", "")
            if wp and (wp.startswith(("/", "\\")) or ".." in wp or ":" in wp):
                err(f"user file {uid}.{e}: windows path must be relative to the emulator folder")

    seen = set()
    for c in cat.get("consoles", []):
        cid = c.get("id")
        if cid in seen:
            err(f"console {cid}: duplicate id")
        seen.add(cid)
        if not c.get("emulators"):
            err(f"console {cid}: needs at least one emulator")
        for e in c.get("emulators", []):
            if e not in emulators:
                err(f"console {cid}: unknown emulator {e!r}")
        for f in c.get("firmware", []):
            if f not in firmware:
                err(f"console {cid}: unknown firmware {f!r}")
        for u in c.get("user_files", []):
            if u not in user_files:
                err(f"console {cid}: unknown user file {u!r}")
        # RomM mapping is folder naming only. The server is entered by the
        # user; the catalog must never point at a ROM source.
        romm = c.get("romm")
        if romm is not None:
            if re.search(r"https?://|//", json.dumps(romm)):
                err(f"console {cid}: romm block must not contain a URL")
            if set(romm) - {"folder", "slugs", "unzip"}:
                err(f"console {cid}: romm block has unknown keys {sorted(set(romm) - {'folder', 'slugs', 'unzip'})}")
            if not re.fullmatch(r"[a-z0-9-]+", romm.get("folder", "")):
                err(f"console {cid}: romm.folder must be a plain lowercase folder name")
            if not romm.get("slugs"):
                err(f"console {cid}: romm.slugs required")

    # Launch recipes: plain arguments and Android activities, never a download.
    for eid, spec in cat.get("launch", {}).items():
        if eid.startswith("_"):
            continue
        if eid not in emulators:
            err(f"launch {eid}: unknown emulator")
            continue
        if re.search(r"https?://", json.dumps(spec)):
            err(f"launch {eid}: must not contain a URL")
        for plat, ls in spec.items():
            if plat not in ("windows", "android"):
                err(f"launch {eid}: unknown platform {plat!r}")
            elif plat not in emulators[eid]:
                err(f"launch {eid}.{plat}: emulator has no {plat} build")
            elif plat == "android":
                for comp in ls.get("components", []):
                    if not re.fullmatch(r"[\w.]+/[\w.]+", comp):
                        err(f"launch {eid}.android: bad component {comp!r}")
                if not ls.get("components"):
                    err(f"launch {eid}.android: components required")
            elif "{rom}" not in ls.get("args", []):
                err(f"launch {eid}.windows: args must include {{rom}}")
    for c in cat.get("consoles", []):
        core = c.get("core")
        if core is not None and not re.fullmatch(r"[a-z0-9_]+", core):
            err(f"console {c.get('id')}: core must be a libretro core name like snes9x")

    if errors:
        print(f"{path.name}: {len(errors)} problem(s)")
        for e in errors:
            print(f"  - {e}")
        return 1
    print(f"{path.name}: OK ({len(cat.get('consoles', []))} consoles, {len(emulators)} emulators, "
          f"{len(firmware)} firmware, {len(user_files)} user files)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
