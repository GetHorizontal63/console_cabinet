# Console Cabinet

Set up emulators for the consoles you own, on **Android** and **Windows**, in one go.

Pick your consoles and Console Cabinet will:

- **Install the emulators** from each project's official releases (GitHub, F-Droid, the project's own site, or the Play Store).
- **Download official firmware** where the console maker publishes it (PS3 and PS Vita, straight from Sony).
- **Check and place the files only you can provide.** Keys, BIOS files and dumped firmware come from your own console; Console Cabinet checks they look right and puts them where each emulator expects them.
- **Download from your own RomM server** (optional). Connect a self-hosted [RomM](https://github.com/rommapp/romm) library and download games into ES-DE style folders (`ROMs/nes`, `ROMs/psx`, …).

> **What it never does:** download games, keys or BIOS files from the internet. There are no ROM sites in this project, and CI rejects any catalog change that adds one.

## Download

Get the latest build from [Releases](https://github.com/GetHorizontal63/console_cabinet/releases):

| Platform | File | Notes |
|---|---|---|
| Android 8.0+ | `ConsoleCabinet-android.apk` | Allow "Install unknown apps" for your browser, then for Console Cabinet so it can install emulators. |
| Windows 10/11 (x64) | `ConsoleCabinet-windows-setup.exe` | Installs for your user only (no administrator prompt) into `%LOCALAPPDATA%\Programs\Console Cabinet`, with a Start menu shortcut, an optional desktop shortcut and an uninstaller in Settings → Apps. |
| Windows, portable | `ConsoleCabinet-windows-x64.zip` | Unzip anywhere and run `console_cabinet.exe`. |

The Windows builds aren't code-signed yet, so SmartScreen may say "Windows protected your PC" the first time: choose **More info → Run anyway**.

## Supported consoles

| Console | Android | Windows | You provide |
|---|---|---|---|
| NES, SNES, Game Boy / Color / Advance, Genesis, Game Gear, Atari 2600/5200 | RetroArch | RetroArch | — |
| Nintendo 64 | Mupen64Plus FZ | Rosalie's Mupen GUI | — |
| Nintendo DS | melonDS | melonDS | — |
| Nintendo 3DS | Azahar | Azahar | `aes_keys.txt` (encrypted games only) |
| GameCube, Wii | Dolphin | Dolphin | — |
| Wii U | — | Cemu | `keys.txt` (encrypted games only) |
| Switch | Eden, Peanuts Native* | Eden | `prod.keys`, `title.keys`, firmware |
| Switch 2 | Banana Native* | — | `prod.keys`, firmware |
| PlayStation | DuckStation (Play Store) | DuckStation | BIOS |
| PlayStation 2 | ARMSX2 (Play Store) | PCSX2 | BIOS |
| PlayStation 3 | ARMSX3 (Play Store) | RPCS3 | — (firmware downloaded from Sony) |
| PSP | PPSSPP (Play Store) | PPSSPP | — |
| PS Vita | Vita3K | Vita3K | — (firmware downloaded from Sony) |
| Xbox | hakuX* | xemu | BIOS, MCPX boot ROM |
| Xbox 360 | XenDroid* | Xenia | — |
| Steam (PC games) | GameNative (Play Store) | use Steam | — |

\* Experimental projects.

## RomM library

Connect a [RomM](https://github.com/rommapp/romm) server you host, from **Home** or **Profile**. Enter its address (`192.168.1.5:8080`, `romm.lan`, or a full `https://` URL), then a username and password or an API token (RomM → Profile → Client tokens). **Allow a self-signed certificate** applies to your server's host only. Then pick your ROMs folder; each console gets an ES-DE style sub-folder (`ROMs/psx`, `ROMs/ps2`, …).

The app has five tabs:

| Tab | What's there |
|---|---|
| **Home** | Featured games (release anniversaries and highly rated titles), *Jump back in*, *Recently added*, and a row per console. Wide screens get a dashboard row. Pull to refresh. |
| **Library** | Your consoles as tiles, with RomM's own platform art. Filter by "Has games" or by maker. Each console opens a grid with search, sort (name, recently added, largest), filters (all, on device, not on device), endless scrolling, and **Download all missing** (one preferred version per game). |
| **Downloads** | Active and finished downloads. Two run at a time, and on Android they keep going in the background with a progress notification and a **Cancel all** action. |
| **PC games** | Windows only: installed Steam, GOG and Epic games, started from the app. |
| **Emulators** | Pick consoles and set up their emulators, firmware and your own files. |
| **Profile** | RomM stats, RetroAchievements username and sync, ROMs folder, appearance, show unidentified games, app updates, emulator folder (Windows), catalog, per-console settings, sign out. |

On each game page you can choose between versions (regions, revisions; USA/World preferred), download, cancel, re-download or delete the files from the device, and see when the same game is already on the device for another console ("ON PS2"). RomM tracking is editable there: now playing, backlog, status, rating, difficulty, completion and *Mark as played now*. The page also shows RetroAchievements progress with unlock dates, the summary, genres, screenshots and file list.

Per-console settings: show or hide, sub-folder name or a separate folder, unzip after download, delete the archive after extracting, a folder per game, and a manual RomM platform match when the slugs differ.

Archives (`.zip`, `.7z`, including archives inside archives) are extracted on Android with Apache Commons Compress, and on Windows with the built-in `tar` (7-Zip is used if installed). Credentials are kept in the system keystore (Android Keystore / Windows Credential Manager). On Android, saving to a shared ROMs folder needs **All files access**; the app asks the first time you download.

The RomM features are ported from the author's romm_to_esde_downloader Android app.

## PC games (Windows)

The **PC games** tab lists your installed Steam, GOG and Epic games and starts them with a click:

| Store | Where it looks | How a game starts |
| --- | --- | --- |
| Steam | The Steam folder (from the registry, else `Program Files (x86)\Steam`), plus every library in `steamapps\libraryfolders.vdf` | `steam://rungameid/<id>` |
| GOG | `C:\GOG Games` or `GOG Galaxy\Games`, plus every game Galaxy registered | The game's own executable, from its `goggame-*.info` |
| Epic | `ProgramData\Epic\EpicGamesLauncher\Data\Manifests` | The Epic launcher's launch link |

A store that isn't at its usual place is asked about once: choose its folder, or say you don't use it. Folders can be changed later in the Stores list on the same tab. Cover art comes from Steam's local cache, Steam's image server, or GOG's public game database (only the game's store ID is sent).

## Appearance

Desktop (840 px wide and up) and mobile have their own layouts for every screen. In **Profile → Appearance** you pick one of ten colourways (red, yellow, green, orange, blue, purple, pink, silver, bronze, gold) and **Dark**, **Light** or **Match system**. Each colourway has its own dark and light shades, and text on the accent colour is picked for contrast. The choice is saved on the device.

## App updates

Console Cabinet watches this repository's latest GitHub Release while it runs: at launch, every 6 hours, and whenever you return to the app (at most once every 30 minutes). Turn this off in Profile; "Check for updates" there checks on demand. On Android it downloads the new APK and hands it to the system installer. On Windows an installed copy downloads the next setup and runs it silently, then starts again; a portable copy downloads the new zip, closes, swaps in the new files and starts again. You can skip a version.

## How the catalog works

Everything the app installs is listed in [`catalog/catalog.json`](catalog/catalog.json). The app fetches the latest copy from this repo at startup, so a broken link can be fixed without a new release. A copy is also built into the app for offline use.

Source types for emulators:

| `type` | Fields | Resolves to |
|---|---|---|
| `github_release` | `repo`, `asset` (regex), optional `tag` | The matching file in the latest (or tagged) release |
| `forgejo_release` | `host`, `repo`, `asset`, optional `tag` | Same, for Forgejo/Gitea hosts such as git.eden-emu.dev |
| `fdroid` | `package` | F-Droid's suggested version |
| `direct` | `url` | A pinned file |
| `play_store` | `package` or `query` | Opens the Play Store |
| `page` | `url` | Opens a download page in the browser |

`firmware` entries must point to the console maker's own update servers. `user_files` entries describe files the user supplies and **must not contain any URL**. Each console's optional `romm` block maps RomM platform slugs to a local folder name; the server address itself is only ever entered by the user. [`tool/validate_catalog.py`](tool/validate_catalog.py) enforces all of this in CI.

## Building

CI builds both apps; you only need Flutter locally to run or debug.

```bash
python tool/bootstrap_platforms.py --platforms android,windows   # generates and patches android/ and windows/
flutter pub get
flutter run -d windows        # or an Android device
flutter test
python tool/validate_catalog.py
```

`android/` and `windows/` are generated by `flutter create` and patched by `tool/bootstrap_platforms.py`, so they're not committed. The patches add permissions, signing, the app name, the download service, and the archive libraries. The script also copies in the native Android code from [`platform/android/`](platform/android): a cached Flutter engine so downloads survive leaving the app, the foreground download service and notifications, and archive extraction.

### Releasing

Push a tag such as `v0.1.0`. The **Release** workflow builds the APK and the Windows zip and publishes them as a GitHub Release.

### Android signing

Without signing secrets, release APKs are signed with a throwaway debug key, and users can't update in place between builds. To sign properly, create a keystore once and keep it safe:

```bash
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w0 upload-keystore.jks   # PowerShell: [Convert]::ToBase64String([IO.File]::ReadAllBytes("upload-keystore.jks"))
```

Then add these repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The base64 output above |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | `upload` |
| `ANDROID_KEY_PASSWORD` | Key password |

Never commit the keystore. `.gitignore` excludes `*.jks` and `key.properties`.

## License

[GPL-3.0](LICENSE). Each emulator keeps its own license; Console Cabinet only downloads them from their official sources and never redistributes them.
