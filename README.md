<p align="center">
  <img src="docs/img/logo.png" width="84" alt="Console Cabinet logo">
</p>

<h1 align="center">Console Cabinet</h1>

<p align="center"><b>Set up emulators for the consoles you own, then tap a game and play it.</b></p>

<p align="center"><img src="docs/img/hero.jpg" alt="Console Cabinet on Windows: the Home page with a featured game, a Play button and a row of games marked On device"></p>

<p align="center"><i>Home on Windows: pick a game you own and it starts in its emulator, inside the app.</i></p>

Console Cabinet runs on **Android** and **Windows**. Pick your consoles, and it installs each emulator from its official releases and downloads official firmware where the console maker publishes it. It checks the files only you can provide (keys, BIOS, dumped firmware) and puts them where each emulator expects them. Connect your own [RomM](https://github.com/rommapp/romm) server and your games land in ES-DE's folders. After that, tapping a game starts it with the right emulator, with no setup screens.

Project home: **https://github.com/GetHorizontal63/console_cabinet**

> [!IMPORTANT]
> Console Cabinet never downloads games, keys or BIOS files from the internet. There are no ROM sites in this project, and CI rejects any catalog change that adds one. Games come from your own RomM server; keys, BIOS files and firmware dumps come from your own consoles.

---

## Contents

| | |
|---|---|
| [Quick start](#quick-start) | Install the app |
| [What you need](#what-you-need) | Your consoles' files, your games, and which emulator plays what |
| [The screen at a glance](#screen) | What everything on Home does |
| [From first launch to playing](#steps) | Eight steps, with pictures |
| [ES-DE folders and launch rules](#esde) | Where games and emulators live, and how games start |
| [Settings](#settings) | Per-console settings, play mode, appearance, updates |
| [PC games (Windows)](#pc-games) | Steam, GOG and Epic games in the same app |
| [Troubleshooting](#troubleshooting) | Fixes for common problems, step by step |
| [Reference](#reference) | Catalog format, building, releasing, signing, files |

---

<a id="quick-start"></a>

## Quick start

| 1. Download | 2. Install | 3. Open |
|---|---|---|
| Get the latest build from **[Releases](https://github.com/GetHorizontal63/console_cabinet/releases)**. | **Windows:** run `ConsoleCabinet-windows-setup.exe`.<br>**Android:** open `ConsoleCabinet-android.apk`. | Start **Console Cabinet** from the Start menu or your app drawer. |

| Platform | File | Notes |
|---|---|---|
| Windows 10/11 (x64) | `ConsoleCabinet-windows-setup.exe` | Installs for your user only (no administrator prompt) into `%LOCALAPPDATA%\Programs\Console Cabinet`. Adds a Start menu shortcut, an optional desktop shortcut, and an uninstaller in **Settings → Apps**. |
| Windows, portable | `ConsoleCabinet-windows-x64.zip` | Unzip anywhere and run `console_cabinet.exe`. |
| Android 8.0+ | `ConsoleCabinet-android.apk` | Allow **Install unknown apps** for your browser. Later, allow it for Console Cabinet too, so it can install emulators. |

> [!NOTE]
> The Windows builds aren't code-signed yet, so the first time, SmartScreen may say **"Windows protected your PC"**. Choose **More info → Run anyway**.

---

<a id="what-you-need"></a>

## What you need

- **Console Cabinet** on a Windows 10/11 PC or an Android 8.0+ device, with an internet connection for the first setup.
- **Your games**, from your own **RomM** server (optional, but it's what makes one-tap play work), or copied into ES-DE's ROMs folder yourself.
- **Files from your own consoles**, for the systems that need them (table below). Console Cabinet checks each file and puts it in place; it never downloads them.
- **ES-DE** (optional). If it's installed, Console Cabinet uses its ROMs folder and, on Windows, its `Emulators` folder. See [ES-DE folders](#esde).

**Which emulator plays what, and what you provide:**

| Console | Android | Windows | You provide |
|---|---|---|---|
| NES, SNES, Game Boy / Color / Advance, Genesis, Game Gear, Atari 2600/5200 | RetroArch | RetroArch | — |
| Nintendo 64 | Mupen64Plus FZ | Rosalie's Mupen GUI | — |
| Nintendo DS | melonDS | melonDS | — |
| Nintendo 3DS | Azahar | Azahar | `aes_keys.txt` (encrypted games only) |
| GameCube, Wii | Dolphin | Dolphin | — |
| Wii U | — | Cemu | `keys.txt` (encrypted games only) |
| Switch | Eden, Peanuts Native\* | Eden | `prod.keys`, `title.keys`, firmware |
| Switch 2 | Banana Native\* | — | `prod.keys`, firmware |
| PlayStation | DuckStation (Play Store) | DuckStation | BIOS |
| PlayStation 2 | ARMSX2 (Play Store) | PCSX2 | BIOS |
| PlayStation 3 | ARMSX3 (Play Store) | RPCS3 | — (firmware downloaded from Sony) |
| PSP | PPSSPP (Play Store) | PPSSPP | — |
| PS Vita | Vita3K | Vita3K | — (firmware downloaded from Sony) |
| Xbox | hakuX\* | xemu | BIOS, MCPX boot ROM |
| Xbox 360 | XenDroid\* | Xenia | — |
| Steam (PC games) | GameNative (Play Store) | use Steam | — |

\* Experimental projects.

---

<a id="screen"></a>

## The screen at a glance

<img src="docs/img/ui-tour.jpg" alt="The Console Cabinet Home page on Windows with numbered callouts">

| # | What it is | What it does |
|:-:|---|---|
| 1 | **Logo** | Goes back to **Home** from anywhere. |
| 2 | **Search** | Searches every game on your RomM server. |
| 3 | **Tabs** | **Home**, **Library** (the games on this device), **Consoles** (everything on your RomM server, to download from), **PC games** (Windows), **Downloads** (the number shows active downloads), **Emulators** (setup) and **Profile** (settings). |
| 4 | **Featured pick** | *Must play*, release anniversaries and other picks from your library. The game's screenshot fills the hero, with its genres, rating, summary and box art. The dashes at the bottom switch between picks. |
| 5 | **Actions** | **Play** (on this device) or **Download**, and **View game** for its page. |
| 6 | **A game on this device** | Marked **On device**. **Click to play.** Right-click (or long press on Android) opens its page. |
| 7 | **A game downloading** | The line under the title shows progress. Click it to open its page. |
| 8 | **Content column** | On desktop, pages keep to the middle 70% of the window, up to 1920 px wide, so wide monitors don't stretch them. The background still fills the window. |

Phones and narrow windows get their own layout, with the tabs along the bottom:

<p align="center"><img src="docs/img/mobile.jpg" alt="Three Android screens: Home with a featured game, a console's game grid, and a game page with a Play button"></p>

---

<a id="steps"></a>

## From first launch to playing

This walkthrough sets up **PlayStation 2** and plays a game. Other consoles work the same way.

### Step 1: Pick your consoles

<img src="docs/img/emulators.jpg" alt="The Emulators tab with SNES, GameCube and PS2 selected">

1. Open the **Emulators** tab.
2. Consoles are grouped by maker (1). **Click a console** to select it (2); click again to clear it (3).
3. Press **Set up N consoles** (4).

Each card also shows what Console Cabinet found on this device:

| Card | Meaning |
| --- | --- |
| Filled with your colour | An emulator and every file it needs were found. Ready to play. |
| Black with a red **X** in the corner | An emulator was found, but official firmware or a required file is missing. Hover over the card, focus it with a controller, or tap the X to see what's missing. |
| Black | No emulator for this console was found. |

The check runs when the tab opens, after setup or an install, and when you come back to the app. On Windows it looks for the emulator's program and for each file where the emulator expects it. On Android it looks for the emulator's app. Emulators keep their keys and BIOS in their own storage, which other apps can't read, so on Android a file counts once you've imported it through Console Cabinet. Optional files never hold a console back.

---

### Step 2: Install emulators and add your files

<table><tr>
<td width="380"><img src="docs/img/setup.png" width="360" alt="The setup screen for PlayStation 2: PCSX2 installed, no firmware needed, and a PS2 BIOS waiting to be imported"></td>
<td>

The setup screen covers every selected console in three parts:

1. **Emulators** install by themselves. On Windows they're unpacked and ready to launch; on Android, the system installer asks you to confirm each one.
2. **Official firmware** downloads straight from the console maker (Sony for PS3 and PS Vita). PS2 has none.
3. **Files only you can provide:** press **Import** and choose the file you dumped from your own console.
4. Each file is checked before it's copied (size, format and, for keys, the expected entries). Files marked **Required** have to be added before that console's games will run.

Press **Done** when you're finished. You can come back at any time from **Emulators → Files & firmware**.

</td></tr></table>

---

### Step 3: Connect your RomM server

<table><tr>
<td width="380"><img src="docs/img/connect.png" width="360" alt="The Connect screen with a server address, username and password"></td>
<td>

Connect from **Home** or **Profile**.

1. **Server address:** `192.168.1.5:8080`, `romm.lan` or a full `https://` URL.
2. Choose **Password** or **API token** (RomM → Profile → Client tokens).
3. Enter your **username and password**, or paste the token.
4. **Allow a self-signed certificate** only if your server uses one. It applies to that server only.
5. Press **Connect**. Your password or token goes into the system keystore (Android Keystore or Windows Credential Manager), never a plain file.

</td></tr></table>

---

### Step 4: Choose your ROMs folder

<table><tr>
<td width="380"><img src="docs/img/roms-folder.png" width="360" alt="Where do your ROMs live? with ES-DE's ROMs folder suggested"></td>
<td>

1. If ES-DE is set up on this device, its ROMs folder is suggested, marked **from ES-DE**.
2. Press **Use …** to accept it, or **Choose another folder**.
3. Each console gets ES-DE's own system folder inside it (`ps2`, `psx`, `n3ds`, `switch-2` …), so ES-DE and Console Cabinet see the same games.

On Android, saving to a shared folder needs **All files access**; the app asks the first time.

</td></tr></table>

---

### Your library

**Library** lists only the games in this device's console folders, so it opens quickly even with a large server. Each file is matched to RomM once for its name and box art, and the match is remembered. Files RomM doesn't know still show, under a cleaned-up file name, and still play. Each card shows a controller badge with its console in the top-right corner. Press refresh to look through the folders again and retry files that had no match.

Game grids use square cells. Each console's covers keep their own shape inside the cell: choose **3:4**, **4:5**, **1:1**, **4:3** or **16:9** in **Consoles → a console → settings → Box art**.

### Step 5: Download a game

<img src="docs/img/game-page.jpg" alt="A game page with version tabs, Play, Re-download and Delete buttons, the cover marked On device, and tracking panels">

1. Choose a **version** (1): regions and revisions are grouped, and USA/World is picked first.
2. Press **Download**. Once the game is on the device, the buttons become **Play**, **Re-download** and **Delete** (2).
3. The cover shows **On device** (3). If another console's folder already has the same game, it shows that console instead, for example **On PS2**.
4. **Tracking** (4) is saved back to RomM: now playing, backlog, status, rating, difficulty, completion and RetroAchievements progress.

**Consoles → a console → Download all missing** fetches one preferred version of every game you don't have yet. Two downloads run at a time. On Android they keep going in the background, with a notification that has **Cancel all**.

---

### Step 6: Play

**Click a game marked On device, or press Play.** That's all. Console Cabinet:

1. Picks the emulator: the one chosen for this game on its page (**Plays in**), else the one chosen for the console in [console settings](#settings), else the console's default. Emulators you added yourself count too.
2. Finds the game file in the console's folder. For multi-file games it picks the file ES-DE would: `.m3u`, then `.cue`, `.gdi`, `.chd`, `.iso` and so on.
3. **Windows:** installs the emulator first if it's missing, plus the RetroArch core if one is needed.<br>**Android:** if the emulator isn't installed, offers to install it.
4. Starts the game with ES-DE's launch rule for that emulator. See [launch rules](#launch-rules).

On Android the emulator opens full screen, and Back returns to Console Cabinet when you're done. On Windows the game runs inside the app (next step).

---

### Step 7: Windowed play (Windows)

<img src="docs/img/play-windowed.jpg" alt="The play screen: the game fills most of the window, with the title above and Full screen and Stop buttons below">

| # | What it is | What it does |
|:-:|---|---|
| 1 | **Title** | The console and the game. The play time is on the right. |
| 2 | **Game** | The emulator's own window, without its border, docked into the app. It takes **78% of the window's area** at the console's shape (4:3, or 16:9 for Wii U, Switch, PS3, Xbox 360, PSP and PS Vita). It moves and minimises with the app. |
| 3 | **Emulator** | Which emulator is running, and the **F11** reminder. |
| 4 | **Full screen** | Switches to full screen. **F11** does the same at any time, even while the game has focus. |
| 5 | **Stop** | Closes the emulator. **Back** does the same. When the emulator closes, you're back where you were. |

---

### Step 8: Wide monitors and full screen

<img src="docs/img/play-wide.jpg" alt="The play screen on a 21:9 monitor: the game on the left and a panel on the right with details, view switch and Stop">

On monitors **21:9 and wider**, the game moves to the left (1) and the details run down the right:

| # | What it is |
|:-:|---|
| 2 | The console and the game |
| 3 | **Now playing:** console, emulator, play time and view |
| 4 | **View:** **Windowed** or **Full screen**, plus the F11 reminder |
| 5 | **Stop game** |

**Full screen** puts the emulator over the whole monitor with no border. Press **F11** to come back to windowed. The default view is set in **Profile → Play** (see [Settings](#settings)).

---

<a id="esde"></a>

## ES-DE folders and launch rules

Console Cabinet doesn't use a folder layout of its own. It uses [ES-DE](https://es-de.org)'s: the same ROMs folder, the same system folder names, the same `Emulators` folder on Windows, and the same launch rules. If you already use ES-DE, both apps share one library and one set of emulators.

<img src="docs/img/esde-layout.png" alt="Three folder trees: ES-DE's ROMs folder with a multi-disc game, ES-DE's Emulators folder on Windows, and ES-DE's settings file">

**1. Games.** The ROMs folder comes from ES-DE's `es_settings.xml` (`ROMDirectory`). Each console uses ES-DE's system name:

| Folder | Console | Folder | Console | Folder | Console |
|---|---|---|---|---|---|
| `nes` | NES | `n64` | Nintendo 64 | `psx` | PlayStation |
| `snes` | SNES | `nds` | Nintendo DS | `ps2` | PlayStation 2 |
| `gb` | Game Boy | `n3ds` | Nintendo 3DS | `ps3` | PlayStation 3 |
| `gbc` | Game Boy Color | `gc` | GameCube | `psp` | PSP |
| `gba` | Game Boy Advance | `wii` | Wii | `psvita` | PS Vita |
| `genesis` | Genesis | `wiiu` | Wii U | `xbox` | Xbox |
| `gamegear` | Game Gear | `switch` | Switch | `xbox360` | Xbox 360 |
| `atari2600` | Atari 2600 | `switch-2` | Switch 2 | `steam` | Steam |
| `atari5200` | Atari 5200 | | | | |

**RomM platforms → ES-DE folders.** Your RomM server can name a platform differently from ES-DE: `playstation`, `ps`, `nintendo-gamecube`, `genesis-slash-megadrive`, `switch2` and so on. Console Cabinet matches each RomM platform to a console by its RomM slug, its folder name on the server (`fs_slug`) or its display name. Case and punctuation are ignored, and every console's known aliases are listed under `romm.slugs` in [`catalog/catalog.json`](catalog/catalog.json). If two RomM platforms match one console, the one with games wins. Downloads always go into the ES-DE folder, whatever the server calls the platform. If a console still shows **Not matched**, pick its RomM platform in **console settings → RomM platform**.

**2. Emulators (Windows).** If ES-DE is installed (`ES-DE.exe` found under `%LOCALAPPDATA%\Programs\ES-DE`, `Program Files\ES-DE`, `%USERPROFILE%\ES-DE` or `C:\ES-DE`), emulators go into its `Emulators` folder under the names ES-DE looks for. Emulators already there are used as they are.

| Emulator | Folder | Emulator | Folder |
|---|---|---|---|
| RetroArch | `RetroArch-Win64` | PPSSPP | `PPSSPP` |
| Dolphin | `Dolphin-x64` | RPCS3 | `rpcs3` |
| DuckStation | `duckstation` | Vita3K | `Vita3K` |
| PCSX2 | `PCSX2` | xemu | `xemu` |
| Cemu | `Cemu` | Xenia | `xenia` |
| melonDS | `melonDS` | Azahar | `azahar` |
| Rosalie's Mupen GUI | `RMG` | Eden | `eden` |

Without ES-DE, emulators go into the install folder set in **Profile → Storage** (default `%USERPROFILE%\ConsoleCabinet`).

**3. Settings.** An empty `ROMDirectory` means ES-DE's default: `/storage/emulated/0/ROMs` on Android, `%USERPROFILE%\ROMs` on Windows. A folder you choose in Console Cabinet takes priority over ES-DE's.

<a id="launch-rules"></a>

### Launch rules

Each emulator's launch rule is in the `launch` section of [`catalog/catalog.json`](catalog/catalog.json), copied from ES-DE's own rules.

| Emulator | Windows command line | Android |
|---|---|---|
| RetroArch | `-L <core> <game>` | RetroActivityFuture with `ROM`, `LIBRETRO`, `CONFIGFILE` |
| Dolphin | `-b -e <game>` | TvMainActivity with `AutoStartFile` |
| DuckStation | `-batch <game>` | EmulationActivity with `bootPath` |
| PCSX2 | `-batch <game>` | — (ARMSX2: VIEW intent) |
| PPSSPP | `<game>` | PpssppActivity, VIEW intent |
| Cemu / Eden | `-g <game>` | Cemu: EmulationActivity; Eden: EmulationActivity |
| melonDS / Azahar | `<game>` | ROM link in the intent |
| Vita3K / ARMSX3 / GameNative | — | Title id or path from the game file, as ES-DE does |
| Rosalie's Mupen GUI | `--nogui -q <game>` | — (Mupen64Plus FZ: VIEW intent) |
| RPCS3 | `--no-gui <game>` | — |
| xemu | `-dvd_path <game>` | — (hakuX: VIEW intent) |
| Xenia | `<game>` | — (XenDroid: VIEW intent) |

On Windows the emulator is always started windowed, and Console Cabinet makes it full screen itself, so switching views never restarts the game. On Android each emulator gets the game the same way ES-DE hands it over: most standalone emulators get a storage document link (ES-DE's `%ROMSAF%`, so give the emulator your ROM folder in its own settings, as ES-DE asks), Eden gets a link from the app's own file provider (`%ROMPROVIDER%`), and RetroArch gets the file path.

#### Your own emulators

No console is locked to the catalog. On the **Emulators** tab, a console's page, its console settings or a game's **Plays in** menu, choose **Add emulator**:

- **Windows:** pick the program and its arguments (`{rom}` is the game file).
- **Android:** pick any installed app and how it gets the game: a storage link (most emulators), a shared link, just opening the app, or a custom intent copied from the emulator's ES-DE rule.

Tick every console it plays. It then shows up wherever emulators are chosen, per console or per game.

#### Two-screen devices (Android)

On devices with a second built-in screen (AYN Thor, Retroid Pocket DS and similar), Console Cabinet puts a companion view on the second screen: the game you have open, and what's playing while you play. DS, 3DS and Wii U games give the second screen to the emulator instead; any other game can do the same from its page (**Second screen: emulator**), for example Switch games with a companion screen. **Profile → Second screen** turns it off.

---

<a id="settings"></a>

## Settings

### Per console

<table><tr>
<td width="380"><img src="docs/img/console-settings.png" width="360" alt="PlayStation 2 console settings: Emulator, Download folder and Archives"></td>
<td>

Open **Consoles → a console → settings**.

1. **Emulator:** **Automatic** uses the catalog's first emulator for your OS that has a launch rule.
2. Or pick one by name. Games then always start in that emulator.
3. **Download folder:** the sub-folder inside your ROMs folder (ES-DE's name by default), or a completely separate folder.

Also here:
- **Show this console**
- **Unzip after download**, with **Delete archive after extracting** and **Extract into a folder per game**
- **RomM platform**, for when your server's platform name doesn't match automatically

</td></tr></table>

### Profile

<table><tr>
<td width="380"><img src="docs/img/profile.png" width="360" alt="Profile settings: Play, Appearance and Storage"></td>
<td>

1. **Play** (Windows): whether games start **Windowed** or **Full screen**.
2. **Appearance:** **Dark**, **Light** or **Match system**, and one of ten colourways.
3. **Storage:** the ROMs folder (marked **from ES-DE** when it came from ES-DE) and, on Windows, the emulator install folder.

Also here:
- **PC game stores** (Windows): where Steam, GOG and Epic live
- RomM stats
- RetroAchievements username and sync
- **Show unidentified games**
- App updates and the catalog
- Sign out

</td></tr></table>

<p align="center"><img src="docs/img/colorways.png" alt="The ten colourways, each shown in dark and light"></p>

Each colourway has its own dark and light shade, and text on the accent colour is picked for contrast. The choice is saved on the device.

### App updates

Console Cabinet checks this repository's latest GitHub Release:

- at launch;
- every 6 hours;
- when you come back to the app, at most once every 30 minutes.

To install an update:

- **Android:** it downloads the new APK and hands it to the system installer.
- **Windows (installed):** it downloads the new setup, runs it silently, then starts again.
- **Windows (portable):** it downloads the new zip, closes, swaps in the new files, then starts again.

You can skip a version. **Profile → App updates** turns automatic checks off, and **Check for updates** checks straight away.

---

<a id="pc-games"></a>

## PC games (Windows)

The **PC games** tab lists your installed Steam, GOG and Epic games and starts them with a click.

| Store | Where it looks | How a game starts |
|---|---|---|
| Steam | The Steam folder (from the registry, else `Program Files (x86)\Steam`), plus every library in `steamapps\libraryfolders.vdf` | `steam://rungameid/<id>` |
| GOG | `C:\GOG Games` or `GOG Galaxy\Games`, plus every game Galaxy registered | The game's own executable, from its `goggame-*.info` |
| Epic | `ProgramData\Epic\EpicGamesLauncher\Data\Manifests` | The Epic launcher's launch link |

If a store isn't in its usual place, the app asks once: choose its folder, or say you don't use it. You can change folders later in **Profile → PC game stores**. Cover art comes from Steam's local cache, Steam's image server, or GOG's public game database; only the game's store ID is sent.

---

<a id="troubleshooting"></a>

## Troubleshooting

Find your symptom below and follow the steps in order.

### 1. Clicking a game opens its page instead of playing

**Cause:** Console Cabinet can't find the game's file on this device.

1. Check that the poster says **On device**. If not, download the game first.
2. Open the console's settings and check **Download folder**. It must be the folder the game is actually in.
3. If you moved your ROMs, update **Profile → Storage → ROMs folder**, or ES-DE's ROM directory if you use that.

### 2. A console shows no games, or "RomM has no platform matching …"

**Cause:** your RomM server names that platform in a way Console Cabinet doesn't recognise.

1. Open the console's settings and look at **RomM platform**. If it says **Not matched**, or it names the wrong platform, press **Choose platform** and pick the right one from your server's list.
2. If it's matched but empty, check that the platform has games in RomM's own web page. Rescan the library there if needed.
3. If the page says every game is **unidentified**, press **Show unidentified games**, or match the games in RomM.

### 3. "No emulator for … on Windows/Android"

1. Check the [table](#what-you-need). Some consoles have no emulator on one OS (Wii U on Android, Switch 2 on Windows).
2. On the **Emulators** tab, press the refresh button (↻) to fetch the latest catalog. New emulators arrive through the catalog without an app update.

### 4. The emulator opens but the game doesn't start

1. Add the files the console needs: **Emulators → the console → Files & firmware**. Look for anything marked **Required**.
2. Some emulators have no command line for games, Vita3K for example. In that case the emulator opens and you start the game from inside it, as with ES-DE.
3. On Android, open the emulator once by hand and finish its own first-run setup, then try again.

### 5. Windows: the game window appears outside the app or flickers into place

1. Wait two or three seconds. Some emulators (RPCS3, Cemu, Xenia) open a loading window before the game window, and Console Cabinet docks whichever window is the game.
2. Press **F11** twice to put it back in place.
3. If the emulator opens its own main window instead of the game, the game file is probably still zipped (see problem 7).

### 6. Windows: "… could not be installed automatically"

**Cause:** that emulator's Windows build comes from a store or web page, not a direct download.

1. Open **Emulators → the console** and use the link there to install it.
2. Put it in ES-DE's `Emulators` folder under the name in the [emulator folder table](#esde) (for example `Emulators\Vita3K`). Console Cabinet finds it there.
3. Click the game again.

### 7. A game is downloaded but stays zipped

1. Turn on **Unzip after download** in the console's settings.
2. Press **Re-download** on the game's page.

### 8. Android: "Console Cabinet needs All files access"

1. Open Android **Settings → Apps → Console Cabinet → Permissions → Files and media** (or **All files access**).
2. Choose **Allow management of all files**, then go back to the app.

### 9. Android: emulators won't install

1. Open Android **Settings → Apps → Console Cabinet → Install unknown apps** and allow it.
2. Return to the app and press **Install** again.
3. Play Store emulators (DuckStation, ARMSX2, ARMSX3, PPSSPP) open in the Play Store; install them there.

### 10. Windows: SmartScreen blocks the installer or the app

1. Choose **More info → Run anyway**. The builds aren't code-signed yet.

> [!NOTE]
> Still stuck? Open an [issue](https://github.com/GetHorizontal63/console_cabinet/issues) with what you clicked, the console, the emulator, and the exact message shown.

---

<a id="reference"></a>

## Reference

### How the catalog works

Everything the app installs is listed in [`catalog/catalog.json`](catalog/catalog.json). At startup the app fetches the latest copy from this repo, so a broken link can be fixed without a new release. A copy is also built into the app for offline use.

| Section | What it holds |
|---|---|
| `consoles` | Each console: maker, launch `year`, emulators, firmware, files you provide, ES-DE folder and RomM slugs (`romm`), RetroArch core (`core`), `dual_screen` for two-screen consoles |
| `emulators` | Where each emulator's Android and Windows builds come from (`source`), and its program file name (`exe`) |
| `firmware` | Official firmware, only from the console maker's own servers |
| `launch` | ES-DE's launch rule for each emulator and OS: Windows command lines (`args`, `fullscreen`, `windowed`, `core_dir`) and Android intents (`components`, `action`, `category`, `data`, `extras`, `bool_extras`, `int_extras`, `array_extras`, `clear_task`). Placeholders: `{rom}` (%ROM%), `{rom_saf}` (%ROMSAF%), `{rom_uri}` (%ROMPROVIDER%), `{rom_contents}` (%INJECT%=%ROM%), `{core}`, `{pkg}` |
| `user_files` | Files only you can provide, with their checks and where they go. **No URLs allowed** |

**Emulator sources:**

| `type` | Fields | Resolves to |
|---|---|---|
| `github_release` | `repo`, `asset` (regex), optional `tag` | The matching file in the latest (or tagged) release |
| `forgejo_release` | `host`, `repo`, `asset`, optional `tag` | The same, for Forgejo/Gitea hosts such as git.eden-emu.dev |
| `fdroid` | `package` | F-Droid's suggested version |
| `direct` | `url` | A pinned file |
| `play_store` | `package` or `query` | Opens the Play Store |
| `page` | `url` | Opens a download page in the browser |

[`tool/validate_catalog.py`](tool/validate_catalog.py) enforces all of this in CI. It checks that:

- firmware comes only from console makers;
- user files contain no URLs;
- launch rules name real emulators and contain no URLs;
- Windows launch rules pass the game (`{rom}`);
- RetroArch cores have valid names.

### Building

CI builds both apps; you only need Flutter locally to run or debug.

```bash
python tool/bootstrap_platforms.py --platforms android,windows   # generates and patches android/ and windows/
flutter pub get
flutter run -d windows        # or an Android device
flutter test
python tool/validate_catalog.py
```

`flutter create` generates `android/` and `windows/`, and `tool/bootstrap_platforms.py` patches them, so they're not committed. The patches add:

- permissions, signing and the app name;
- the download service and the archive libraries;
- the game file provider (Android);
- the Windows file details (version, GPL-3.0 copyright).

The script also copies in the native Android code from [`platform/android/`](platform/android):

- a cached Flutter engine, so downloads survive leaving the app;
- the foreground download service and its notifications;
- archive extraction;
- the game launcher that hands games to emulators.

### Releasing

Push a tag such as `v0.2.4`. The **Release** workflow builds the APK, the Windows zip and the Windows installer (Inno Setup, [`installer/console_cabinet.iss`](installer/console_cabinet.iss)), and publishes them as a GitHub Release.

### Android signing

Android only installs an update over an app signed with the same key. Without signing secrets every build would get a new throwaway key, so the **Release** workflow refuses to publish a tagged build without them. Set them up once:

```bash
python scripts/setup_android_signing.py
```

It creates the keystore outside the repository (`~/.console_cabinet/`, back it up) and stores it in the repository's Actions secrets with `gh`. Copies installed before the key existed need one last uninstall; the app's updater explains this if it finds the keys differ. To do it by hand instead:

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

### Known limits

- Docking emulators inside the app is Windows only. On Android, emulators always run full screen in their own app.
- Some emulators can't be started on a game directly; ES-DE can't start them that way either. These open, and you start the game from inside the emulator.
- The Windows builds aren't code-signed yet.
- Without the signing secrets above, tagged releases fail on purpose rather than ship an APK that can't update in place.

<details>
<summary><b>How it works</b> (for the curious and for developers)</summary>

#### Starting a game

1. **Emulator:** the user's choice for the console, else the first emulator with an installed Windows build and a launch rule, else the first with a launch rule (`GameLauncher.emulatorFor`).
2. **Game file:** the download record first, then `<console folder>/<file name>`. Folders are searched two levels deep, skipping images, text and save files; files are ranked `.m3u` > `.cue` > `.gdi` > `.chd` > `.iso` > … > anything else, then by depth, then by size.
3. **Windows:**
   - The emulator is found from the install record, then in ES-DE's `Emulators` folder; if neither has it, it's installed.
   - RetroArch cores come from the libretro buildbot (`<core>_libretro.dll.zip`) into `cores\`.
   - The process starts with the windowed arguments, then the game's arguments.
4. **Android:** a method-channel call to `GameLauncher.kt`, which:
   - tries each activity in the rule;
   - fills `{rom}`, `{rom_saf}` (a `com.android.externalstorage.documents` link), `{rom_uri}` (a FileProvider link, the only one given a read grant), `{rom_contents}`, `{core}` and `{pkg}`;
   - user-added apps without an activity are matched by package, action and link (with the file's type if needed);
   - starts it on the main display, closing the companion screen first for two-screen games.
   - sets the action, category, data and extras.

#### Docking on Windows (`win_dock.dart`)

FFI calls to `user32.dll`:

- **Find the windows.** The emulator's game window is its largest visible top-level window. The app's own window is found by its class, `FLUTTER_RUNNER_WIN32_WINDOW`.
- **Make the game window part of the app.** Its caption, frame and system menu are removed. Then `SetWindowLongPtrW(GWLP_HWNDPARENT)` makes the app window its owner, so it stays above the app, minimises with it and has no taskbar button.
- **Keep it in place.** Every 120 ms, the play area's position is converted to screen pixels (`ClientToScreen` and the display's pixel ratio), and the window is moved there with `SetWindowPos`.
- **Full screen.** The same window is sized to the monitor's rectangle (`MonitorFromWindow` and `GetMonitorInfoW`).
- **F11.** `GetAsyncKeyState` catches it while the game has focus.

#### Files

```
lib/main.dart                     App entry, theme, update watcher
lib/app_services.dart             Services wiring (settings, catalog, installer, RomM, PC library)
lib/models/catalog.dart           Catalog model, including launch rules (LaunchSpec)
lib/services/esde.dart            ES-DE settings, ROMs folder, Emulators folder and names
lib/services/game_launcher.dart   Emulator choice, game file choice, starting games
lib/services/win_dock.dart        Windows: docking, full screen, F11
lib/services/installer.dart       Emulator installs and official firmware
lib/services/user_file_importer.dart  Checking and placing your own files
lib/services/pc_library.dart      Steam, GOG and Epic detection and launch
lib/services/app_updater.dart     Release watcher and self-update
lib/screens/play_screen.dart      Windows play screen (windowed, wide, full screen)
lib/screens/romm/                 Home, Library, Consoles, game page, downloads, profile, settings
lib/ui/                           Theme, shared widgets, navigation, desktop width
platform/android/kotlin/          Native Android: downloads, archives, game launcher
catalog/catalog.json              Everything the app installs, and how games start
installer/console_cabinet.iss     Windows installer
tool/bootstrap_platforms.py       Generates and patches android/ and windows/
tool/validate_catalog.py          Catalog rules enforced in CI
tool/readme_figures.py            Rebuilds the pictures in docs/img
docs/img/                         Pictures used in this README
```

The pictures in this README are drawn by [`tool/readme_figures.py`](tool/readme_figures.py) in the app's own style, with made-up game titles. Run `python tool/readme_figures.py` (it needs Chrome and Pillow) to rebuild them.
</details>

## License

[GPL-3.0](LICENSE). Each emulator keeps its own license. Console Cabinet downloads emulators only from their official sources and never redistributes them.

<p align="center"><sub>Console Cabinet · RomM features ported from romm_to_esde_downloader · Folder and launch standards from ES-DE</sub></p>
