import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/catalog.dart';
import 'esde.dart';
import 'native_bridge.dart';
import 'settings.dart';

/// How ready a console is to play on this device.
enum Readiness {
  /// No emulator for it was found.
  none,

  /// An emulator was found, but firmware or a required file is missing.
  partial,

  /// An emulator and everything it needs were found.
  ready,
}

/// The result of checking one console.
class ConsoleCheck {
  const ConsoleCheck(this.state, {this.found = const [], this.missing = const []});

  final Readiness state;

  /// Names of the emulators found for the console.
  final List<String> found;

  /// What is still missing, one plain line each.
  final List<String> missing;

  /// The text shown when a partly ready console is highlighted.
  String get summary => [
        if (found.isNotEmpty) 'Found: ${found.join(', ')}',
        if (missing.isNotEmpty) 'Missing:',
        for (final m in missing) '• $m',
      ].join('\n');
}

/// Decides how ready [console] is from what a scan found. Pure, so the rules
/// can be tested without a device: [hasEmulator] says whether an emulator is
/// on this device, [hasFirmware] whether official firmware was fetched, and
/// [hasFile] whether a required file the user provides is in place for any
/// of the emulators found (by id).
ConsoleCheck checkConsole(
  Console console,
  Catalog catalog,
  HostOs os, {
  required bool Function(Emulator emu) hasEmulator,
  required bool Function(Firmware fw) hasFirmware,
  required bool Function(UserFile file, List<String> emulatorIds) hasFile,
}) {
  final present = catalog.emulatorsFor(console, os).where(hasEmulator).toList();
  if (present.isEmpty) return const ConsoleCheck(Readiness.none);

  final ids = [for (final e in present) e.id];
  final missing = <String>[
    for (final fw in catalog.firmwareFor(console))
      if (!hasFirmware(fw)) '${fw.name} (${fw.fileName})',
    for (final uf in catalog.userFilesFor(console))
      if (uf.required && !hasFile(uf, ids)) uf.name,
  ];
  return ConsoleCheck(
    missing.isEmpty ? Readiness.ready : Readiness.partial,
    found: [for (final e in present) e.name],
    missing: missing,
  );
}

/// Looks on this device for the emulators, firmware and files each console
/// needs.
///
/// Windows: an emulator counts when its program file exists (where Console
/// Cabinet installed it, in ES-DE's Emulators folder, or where the user
/// pointed an added one); files count when they sit where the emulator
/// expects them.
///
/// Android: an emulator counts when its app is installed. Emulators keep
/// keys and BIOS files in their own private storage, which other apps can't
/// read, so a file counts once it was checked and handed over through
/// Console Cabinet.
class ReadinessScanner {
  ReadinessScanner(this.catalog, this.settings);
  final Catalog catalog;
  final Settings settings;

  /// Android: where the browser saves official firmware.
  static const androidDownloads = '/storage/emulated/0/Download';

  Future<Map<String, ConsoleCheck>> scanAll() async {
    final os = HostOs.current;
    final placed = settings.placedFiles;
    final exes = <String, String>{}; // Windows: emulator id -> program file found
    final present = <String>{};

    if (os == HostOs.android) {
      final apps = {for (final a in await NativeBridge.installedApps()) a.package};
      final installed = settings.installed;
      for (final c in catalog.consoles) {
        for (final e in catalog.emulatorsFor(c, os)) {
          if (present.contains(e.id)) continue;
          final pkgs = _androidPackages(e);
          // No package name known: fall back to Console Cabinet's own install record.
          final ok = pkgs.isEmpty ? installed.containsKey(e.id) : pkgs.any(apps.contains);
          if (ok) present.add(e.id);
        }
      }
    } else {
      final installed = settings.installed;
      final seen = <String>{};
      for (final c in catalog.consoles) {
        for (final e in catalog.emulatorsFor(c, os)) {
          if (!seen.add(e.id)) continue;
          final exe = await _windowsExe(e, installed[e.id]?.exePath);
          if (exe != null) {
            present.add(e.id);
            exes[e.id] = exe;
          }
        }
      }
    }

    Future<bool> firmwareThere(Firmware fw) async {
      if (placed.contains('fw:${fw.id}')) return true;
      final dir = os == HostOs.android ? androidDownloads : p.join(settings.installRoot, 'firmware');
      return _exists(File(p.join(dir, fw.fileName)));
    }

    Future<bool> fileThere(UserFile uf, List<String> ids) async {
      if (os == HostOs.windows) {
        for (final id in ids) {
          final rel = uf.targets[id]?.windowsPath;
          final exe = exes[id];
          if (rel == null || exe == null) continue;
          if (await _targetFilled(p.join(p.dirname(exe), rel), uf)) return true;
        }
      }
      return placed.contains(uf.id);
    }

    // Look everything up first, then apply the (synchronous) rules.
    final fwOk = {for (final fw in catalog.firmware.values) fw.id: await firmwareThere(fw)};
    final result = <String, ConsoleCheck>{};
    for (final c in catalog.consoles) {
      final ids = [for (final e in catalog.emulatorsFor(c, os)) if (present.contains(e.id)) e.id];
      final fileOk = {for (final uf in catalog.userFilesFor(c)) uf.id: await fileThere(uf, ids)};
      result[c.id] = checkConsole(
        c,
        catalog,
        os,
        hasEmulator: (e) => present.contains(e.id),
        hasFirmware: (fw) => fwOk[fw.id] ?? false,
        hasFile: (uf, _) => fileOk[uf.id] ?? false,
      );
    }
    return result;
  }

  /// Android package names an emulator can be installed under.
  Set<String> _androidPackages(Emulator e) {
    final user = catalog.userEmulator(e.id);
    if (user != null) return {if (user.package != null && user.package!.isNotEmpty) user.package!};
    final spec = catalog.launch[e.id]?[HostOs.android];
    return {
      if (e.buildFor(HostOs.android)?.source.package != null) e.buildFor(HostOs.android)!.source.package!,
      for (final c in spec?.components ?? const <String>[]) c.split('/').first,
      ...?spec?.packages,
    };
  }

  /// Windows: the emulator's program file, if it is on disk.
  Future<String?> _windowsExe(Emulator e, String? recorded) async {
    final user = catalog.userEmulator(e.id);
    if (user != null) {
      final exe = user.exe;
      return exe != null && await _exists(File(exe)) ? exe : null;
    }
    if (recorded != null && await _exists(File(recorded))) return recorded;
    final pattern = e.buildFor(HostOs.windows)?.exe;
    if (pattern == null) return null;
    try {
      return await EsDe.findEmulatorExe(e.id, RegExp(pattern, caseSensitive: false));
    } catch (_) {
      return null;
    }
  }

  /// Whether a user file's target is filled: the file itself, or for a
  /// target ending in "/" a folder holding at least one file (firmware
  /// folders need an .nca).
  static Future<bool> _targetFilled(String target, UserFile uf) async {
    if (!target.endsWith('/') && !target.endsWith(r'\')) return _exists(File(target));
    final dir = Directory(target);
    try {
      if (!await dir.exists()) return false;
      await for (final e in dir.list(recursive: uf.pickFolder, followLinks: false)) {
        if (e is! File) continue;
        if (!uf.pickFolder || p.extension(e.path).toLowerCase() == '.nca') return true;
      }
    } catch (_) {}
    return false;
  }

  static Future<bool> _exists(File f) async {
    try {
      return await f.exists();
    } catch (_) {
      return false;
    }
  }
}
