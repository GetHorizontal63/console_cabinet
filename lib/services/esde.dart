import 'dart:io';

import 'package:path/path.dart' as p;

/// Reads an existing ES-DE setup so Console Cabinet uses the same ROMs folder.
/// Console folder names already follow ES-DE's system names (nes, snes, psx,
/// ps2, n3ds, gc, psvita ...), so games land where ES-DE expects them.
class EsDe {
  static String get _home => Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';

  /// Where ES-DE keeps es_settings.xml, most likely first.
  static List<String> get settingsFiles => Platform.isAndroid
      ? const [
          '/storage/emulated/0/ES-DE/settings/es_settings.xml',
          '/sdcard/ES-DE/settings/es_settings.xml',
        ]
      : [
          p.join(_home, 'ES-DE', 'settings', 'es_settings.xml'),
          p.join(_home, '.emulationstation', 'es_settings.xml'),
        ];

  /// ES-DE's ROM directory, or null when ES-DE isn't set up here (or the file
  /// can't be read yet, e.g. before Android's "All files access" is granted).
  static Future<String?> romDirectory() async {
    for (final path in settingsFiles) {
      try {
        final f = File(path);
        if (!await f.exists()) continue;
        final xml = await f.readAsString();
        final m = RegExp(r'<string\s+name="ROMDirectory"\s+value="([^"]*)"').firstMatch(xml);
        var dir = m?.group(1)?.trim() ?? '';
        // Empty means ES-DE's default: ROMs in the home folder / internal storage.
        if (dir.isEmpty) dir = Platform.isAndroid ? '/storage/emulated/0/ROMs' : p.join(_home, 'ROMs');
        if (dir.startsWith('~')) dir = p.join(_home, dir.substring(1).replaceFirst(RegExp(r'^[/\\]'), ''));
        if (dir.contains('%')) continue; // %ESPATH% and friends: portable installs we can't resolve
        return p.normalize(dir);
      } catch (_) {}
    }
    return null;
  }

  /// Windows: ES-DE's own folder (where ES-DE.exe lives), or null.
  static String? esPath() {
    if (!Platform.isWindows) return null;
    final env = Platform.environment;
    final candidates = [
      if (env['LOCALAPPDATA'] != null) p.join(env['LOCALAPPDATA']!, 'Programs', 'ES-DE'),
      if (env['ProgramFiles'] != null) p.join(env['ProgramFiles']!, 'ES-DE'),
      p.join(_home, 'ES-DE'),
      r'C:\ES-DE',
    ];
    for (final d in candidates) {
      if (File(p.join(d, 'ES-DE.exe')).existsSync()) return d;
    }
    return null;
  }

  /// Windows: ES-DE's Emulators folder (%ESPATH%\Emulators), where its find
  /// rules look first. Null when ES-DE isn't installed or the folder isn't writable.
  static String? emulatorsDir() {
    final es = esPath();
    if (es == null) return null;
    final dir = Directory(p.join(es, 'Emulators'));
    try {
      dir.createSync(recursive: true);
      final probe = File(p.join(dir.path, '.cc_write_test'));
      probe.writeAsStringSync('');
      probe.deleteSync();
      return dir.path;
    } catch (_) {
      return null;
    }
  }

  /// Folder names ES-DE's Windows find rules expect under Emulators.
  static const emulatorFolders = {
    'retroarch': 'RetroArch-Win64',
    'dolphin': 'Dolphin-x64',
    'duckstation': 'duckstation',
    'pcsx2': 'PCSX2',
    'armsx2': 'PCSX2',
    'ppsspp': 'PPSSPP',
    'rpcs3': 'rpcs3',
    'vita3k': 'Vita3K',
    'xemu': 'xemu',
    'xenia': 'xenia',
    'cemu': 'Cemu',
    'melonds': 'melonDS',
    'azahar': 'azahar',
    'rmg': 'RMG',
    'eden': 'eden',
  };

  /// Where an emulator goes in ES-DE's layout, or null to use the app's own folder.
  static String? emulatorDir(String emulatorId) {
    final root = emulatorsDir();
    if (root == null) return null;
    return p.join(root, emulatorFolders[emulatorId] ?? emulatorId);
  }

  /// Windows: an emulator already sitting in ES-DE's Emulators folder (set up
  /// by hand or by ES-DE users), found by its program file name.
  static Future<String?> findEmulatorExe(String emulatorId, RegExp exe) async {
    final es = esPath();
    if (es == null) return null;
    final dir = Directory(p.join(es, 'Emulators', emulatorFolders[emulatorId] ?? emulatorId));
    if (!await dir.exists()) return null;
    try {
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is! File || !exe.hasMatch(p.basename(e.path))) continue;
        if (p.split(p.relative(e.path, from: dir.path)).length <= 2) return e.path;
      }
    } catch (_) {}
    return null;
  }
}
