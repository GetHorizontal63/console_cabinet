import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../app_services.dart';
import '../models/catalog.dart';
import '../romm/romm_models.dart';
import 'archive_extractor.dart';
import 'downloader.dart';
import 'esde.dart';
import 'installer.dart';
import 'native_bridge.dart';
import 'retroarch_cmd.dart';
import 'win_job.dart';

/// A game started on Windows; the play screen docks and watches it.
class RunningGame {
  RunningGame({
    required this.process,
    required this.emulator,
    required this.console,
    required this.title,
    this.rom,
    this.exePath,
  }) : startedAt = DateTime.now() {
    // Nobody reads the emulator's console output; drain it so a chatty
    // emulator never stalls on a full pipe.
    process.stdout.drain<void>().catchError((_) {});
    process.stderr.drain<void>().catchError((_) {});
  }

  final Process process;
  final Emulator emulator;
  final Console console;
  final String title;

  /// The RomM game being played, for the play screen's guide panel.
  final Rom? rom;

  /// The emulator's executable, so the play screen can read its key bindings.
  final String? exePath;
  final DateTime startedAt;
}

/// The chosen emulator isn't installed (Android); the caller can offer to install it.
class EmulatorMissing implements Exception {
  EmulatorMissing(this.emulator);
  final Emulator emulator;
  @override
  String toString() => '${emulator.name} is not installed.';
}

/// Something stopped the game from starting, in words the user can act on.
class LaunchProblem implements Exception {
  LaunchProblem(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Starts a game the way ES-DE does: pick the console's emulator, find the
/// game file in the ES-DE ROMs folder and pass it on the emulator's command
/// line (Windows) or in its launch intent (Android). No setup step: a missing
/// Windows emulator or RetroArch core is fetched first.
class GameLauncher {
  GameLauncher(this.s);
  final AppServices s;

  static final _os = HostOs.current;

  /// File types tried first when a game is a folder, most specific first,
  /// the same files ES-DE would be pointed at.
  static const _priority = [
    '.m3u', '.cue', '.gdi', '.chd', '.iso', '.rvz', '.wbfs', '.gcz', '.ciso', '.cso', '.pbp',
    '.wua', '.wux', '.wud', '.rpx', '.xci', '.nsp', '.3ds', '.cci', '.cxi', '.app', '.xex',
  ];
  static const _skip = {
    '.txt', '.nfo', '.part', '.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp', '.xml', '.json',
    '.md', '.pdf', '.sav', '.srm', '.state', '.dat', '.sfv', '.md5', '.sha1', '.log',
  };

  /// The emulator a game plays with here: the one picked for that game,
  /// else the one picked for its console, else the first that has a launch
  /// recipe for this OS, else the first one at all. Emulators the user added
  /// count like catalog ones.
  Emulator? emulatorFor(Console c, {Rom? rom}) {
    final options = s.catalog.emulatorsFor(c, _os);
    if (options.isEmpty) return null;
    for (final chosen in [if (rom != null) s.settings.emulatorForGame(rom.id), s.settings.emulatorFor(c.id)]) {
      if (chosen == null) continue;
      for (final e in options) {
        if (e.id == chosen) return e;
      }
    }
    if (_os == HostOs.windows) {
      final installed = s.settings.installed;
      for (final e in options) {
        if (installed.containsKey(e.id) && s.catalog.launchFor(e.id, _os) != null) return e;
      }
    }
    for (final e in options) {
      if (s.catalog.launchFor(e.id, _os) != null) return e;
    }
    return options.first;
  }

  /// The file to hand the emulator, or null when the game isn't on this device.
  Future<String?> romPath(Rom rom, Console c) async {
    final entry = s.rommStore.installedFor(rom.id);
    final candidates = <String>[];
    if (entry != null) {
      for (final n in entry.names) {
        candidates.add(p.isAbsolute(n) ? n : p.join(entry.dir, n));
      }
      if (entry.names.isEmpty) candidates.add(entry.dir);
    }
    final folder = s.session.folderFor(c);
    candidates.addAll([
      p.join(folder, rom.fsName),
      p.join(folder, rom.fsNameNoExt),
    ]);
    final found = <String>[];
    for (final cand in candidates) {
      if (await File(cand).exists()) {
        found.add(cand);
      } else if (await Directory(cand).exists()) {
        final inner = await _pickIn(Directory(cand));
        if (inner != null) found.add(inner);
      }
    }
    if (found.isEmpty) return null;
    found.sort((a, b) => _rank(a).compareTo(_rank(b)));
    return found.first;
  }

  static int _rank(String path) {
    final i = _priority.indexOf(p.extension(path).toLowerCase());
    return i < 0 ? _priority.length : i;
  }

  Future<String?> _pickIn(Directory dir) async {
    final files = <File>[];
    try {
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is! File) continue;
        if (p.split(p.relative(e.path, from: dir.path)).length > 2) continue;
        if (_skip.contains(p.extension(e.path).toLowerCase())) continue;
        files.add(e);
      }
    } catch (_) {
      return null;
    }
    if (files.isEmpty) return null;
    final sizes = <String, int>{};
    for (final f in files) {
      try {
        sizes[f.path] = await f.length();
      } catch (_) {
        sizes[f.path] = 0;
      }
    }
    files.sort((a, b) {
      final r = _rank(a.path).compareTo(_rank(b.path));
      if (r != 0) return r;
      final d = p.split(a.path).length.compareTo(p.split(b.path).length);
      if (d != 0) return d;
      return (sizes[b.path] ?? 0).compareTo(sizes[a.path] ?? 0);
    });
    return files.first.path;
  }

  /// Starts [rom]. Windows returns the running game; Android hands the game to
  /// the emulator app and returns null.
  Future<RunningGame?> launch(Rom rom, Console c, {StatusCallback? onStatus}) async {
    final emu = emulatorFor(c, rom: rom);
    if (emu == null) {
      throw LaunchProblem('No emulator for ${c.name} on ${_os.label} yet. Add one in Emulators › ${c.shortName}.');
    }
    onStatus?.call('Finding the game…', null);
    final rom0 = await romPath(rom, c);
    if (rom0 == null) {
      throw LaunchProblem('${rom.name} isn\'t in ${s.session.folderFor(c)}. Download it first.');
    }
    if (_os == HostOs.windows) return _launchWindows(emu, rom, rom0, c, onStatus);
    await _launchAndroid(emu, rom, rom0, c, onStatus);
    return null;
  }

  // ---------------------------------------------------------------- Windows

  Future<String> _exeFor(Emulator emu, StatusCallback? onStatus) async {
    if (emu.user) {
      final exe = s.catalog.userEmulator(emu.id)?.exe;
      if (exe == null || !await File(exe).exists()) {
        throw LaunchProblem('${emu.name} isn\'t at ${exe ?? 'the path you gave'} any more. Edit it in Emulators.');
      }
      return exe;
    }
    final saved = s.settings.installed[emu.id]?.exePath;
    if (saved != null && await File(saved).exists()) return saved;
    final build = emu.buildFor(HostOs.windows)!;
    final pattern = RegExp(build.exe ?? r'\.exe$', caseSensitive: false);
    final esde = await EsDe.findEmulatorExe(emu.id, pattern);
    if (esde != null) return esde;
    onStatus?.call('Installing ${emu.name}…', null);
    await s.installer.installEmulator(emu, onStatus: onStatus, autoOpen: false);
    final exe = s.settings.installed[emu.id]?.exePath;
    if (exe == null || !await File(exe).exists()) {
      throw LaunchProblem('${emu.name} could not be installed automatically. Install it from Emulators.');
    }
    return exe;
  }

  Future<String> _retroArchCore(String exeDir, LaunchSpec spec, Console c, StatusCallback? onStatus) async {
    final core = c.core;
    if (core == null) throw LaunchProblem('No RetroArch core is set for ${c.name}.');
    final dir = Directory(p.join(exeDir, spec.coreDir ?? 'cores'));
    final dll = File(p.join(dir.path, '${core}_libretro.dll'));
    if (await dll.exists()) return dll.path;
    onStatus?.call('Getting the $core core…', null);
    await dir.create(recursive: true);
    final zip = File(p.join(dir.path, '${core}_libretro.dll.zip'));
    await Downloader().download(
      'https://buildbot.libretro.com/nightly/windows/x86_64/latest/${core}_libretro.dll.zip',
      zip,
      onProgress: (got, total) =>
          onStatus?.call('Getting the $core core…', total == null || total == 0 ? null : got / total),
    );
    await ArchiveExtractor.extract(zip, dir, nested: false);
    if (await zip.exists()) await zip.delete();
    if (!await dll.exists()) throw LaunchProblem('Could not get the RetroArch $core core.');
    return dll.path;
  }

  Future<RunningGame> _launchWindows(
      Emulator emu, Rom rom, String path, Console c, StatusCallback? onStatus) async {
    final spec = s.catalog.launchFor(emu.id, HostOs.windows);
    final exe = await _exeFor(emu, onStatus);
    final exeDir = p.dirname(exe);
    if (spec == null) {
      // No command line for this emulator (ES-DE has none either): open it on the game's folder.
      final proc = await Process.start(exe, const [], workingDirectory: exeDir);
      WinJob.adopt(proc.pid);
      return RunningGame(process: proc, emulator: emu, console: c, title: rom.name, rom: rom, exePath: exe);
    }
    final core = spec.args.any((a) => a.contains('{core}')) ? await _retroArchCore(exeDir, spec, c, onStatus) : '';
    String fill(String a) => a.replaceAll('{rom}', path).replaceAll('{core}', core);
    // Always start windowed: the play screen docks it, or makes it full screen itself.
    final args = [
      ...await _dockedSettings(emu, exeDir),
      ...[...spec.windowed, ...spec.args].map(fill),
    ];
    onStatus?.call('Starting ${emu.name}…', null);
    final proc = await Process.start(exe, args, workingDirectory: exeDir);
    // Ends with the app, even if the app is closed or crashes mid-game.
    WinJob.adopt(proc.pid);
    return RunningGame(process: proc, emulator: emu, console: c, title: rom.name, rom: rom, exePath: exe);
  }

  /// Settings layered over the emulator's own for a game played inside the
  /// app, without changing its saved config. RetroArch pauses whenever its
  /// window loses focus, which inside the app means every click on the guide
  /// panel; turn that off for these runs. Also open RetroArch's local
  /// command port for the play screen's controller menu.
  Future<List<String>> _dockedSettings(Emulator emu, String exeDir) async {
    if (emu.id != 'retroarch') return const [];
    final f = File(p.join(exeDir, 'console-cabinet.cfg'));
    try {
      await f.writeAsString('# Written by Console Cabinet for games played inside the app.\n'
          'pause_nonactive = "false"\n'
          '# Local command port: the in-game menu pauses, saves, loads and resets through it.\n'
          'network_cmd_enable = "true"\n'
          'network_cmd_port = "${RetroArchCmd.port}"\n');
      return ['--appendconfig=${f.path}'];
    } catch (_) {
      return const []; // Read-only install: RetroArch still runs, it just pauses on focus loss.
    }
  }

  // ---------------------------------------------------------------- Android

  /// Hands the game to the Android emulator the way ES-DE does: its own
  /// activity, action, data and extras, with the game as a file path, a
  /// storage document link or a shared link, whichever that emulator takes.
  ///
  /// On a two-screen device the emulator gets the second screen for
  /// two-screen consoles (DS, 3DS, Wii U); for other games Console Cabinet's
  /// companion screen stays there, showing the game being played.
  Future<void> _launchAndroid(Emulator emu, Rom rom, String path, Console c, StatusCallback? onStatus) async {
    final spec = s.catalog.launchFor(emu.id, HostOs.android);
    final user = s.catalog.userEmulator(emu.id);
    final pkg = user?.package ?? emu.buildFor(HostOs.android)?.source.package;
    final releaseSecond = !s.settings.useSecondScreen || (s.settings.secondScreenForGame(rom.id) ?? c.dualScreen);
    if (spec == null) {
      if (pkg != null && await NativeBridge.openApp([pkg], releaseSecondScreen: releaseSecond)) {
        if (user != null) return; // the user chose "just open the app"
        throw LaunchProblem('${emu.name} can\'t be started on a game directly. Pick the game in ${emu.name}.');
      }
      throw EmulatorMissing(emu);
    }
    onStatus?.call('Starting ${emu.name}…', null);
    try {
      await NativeBridge.launchGame(spec.toAndroid(), path,
          core: c.core, releaseSecondScreen: releaseSecond, title: rom.name, console: c.name);
    } on PlatformException catch (e) {
      if (e.code == 'notInstalled') {
        if (user != null) throw LaunchProblem('${emu.name} (${user.package}) isn\'t installed, or can\'t open games this way.');
        throw EmulatorMissing(emu);
      }
      throw LaunchProblem(e.message ?? 'Could not start ${emu.name}.');
    }
  }
}
