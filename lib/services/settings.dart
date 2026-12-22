import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalog.dart';

/// What Console Cabinet installed, so it can show versions and launch emulators.
class InstalledRecord {
  InstalledRecord({required this.version, this.exePath});

  factory InstalledRecord.fromJson(Map<String, dynamic> j) =>
      InstalledRecord(version: j['version'] as String? ?? '', exePath: j['exe'] as String?);

  final String version;

  /// Windows: full path to the emulator's executable.
  final String? exePath;

  Map<String, dynamic> toJson() => {'version': version, if (exePath != null) 'exe': exePath};
}

class Settings {
  Settings._(this._prefs);

  static Future<Settings> load() async => Settings._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  static const _kInstallRoot = 'install_root';
  static const _kInstalled = 'installed';

  /// Windows: the folder every emulator is installed under, one subfolder each.
  String get installRoot {
    final saved = _prefs.getString(_kInstallRoot);
    if (saved != null && saved.isNotEmpty) return saved;
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
    return p.join(home, 'ConsoleCabinet');
  }

  Future<void> setInstallRoot(String path) => _prefs.setString(_kInstallRoot, path);

  static const _kCheckUpdates = 'check_updates';
  static const _kSkippedUpdate = 'skipped_update';

  /// Look for a newer Console Cabinet release at launch.
  bool get checkUpdates => _prefs.getBool(_kCheckUpdates) ?? true;
  Future<void> setCheckUpdates(bool v) => _prefs.setBool(_kCheckUpdates, v);

  /// A version the user chose to skip; automatic checks stay quiet about it.
  String? get skippedUpdate => _prefs.getString(_kSkippedUpdate);
  Future<void> skipUpdate(String version) => _prefs.setString(_kSkippedUpdate, version);

  static const _kColorway = 'colorway';
  static const _kAppearance = 'appearance';

  /// Accent colourway name (red, yellow, green, ...). Saved per device.
  String? get colorway => _prefs.getString(_kColorway);
  Future<void> setColorway(String name) => _prefs.setString(_kColorway, name);

  /// dark, light or system. Saved per device.
  String? get appearance => _prefs.getString(_kAppearance);
  Future<void> setAppearance(String name) => _prefs.setString(_kAppearance, name);

  /// Windows: start games docked in the app ("windowed", the default) or full screen.
  bool get playFullscreen => _prefs.getString('play_mode') == 'fullscreen';
  Future<void> setPlayFullscreen(bool v) => _prefs.setString('play_mode', v ? 'fullscreen' : 'windowed');

  /// The emulator chosen for a console; null uses the catalog's first one for this OS.
  String? emulatorFor(String consoleId) => _prefs.getString('emu_for_$consoleId');
  Future<void> setEmulatorFor(String consoleId, String? emulatorId) => emulatorId == null
      ? _prefs.remove('emu_for_$consoleId')
      : _prefs.setString('emu_for_$consoleId', emulatorId);

  /// The emulator chosen for one game (RomM rom id), over the console's.
  /// Null plays it with the console's emulator.
  String? emulatorForGame(int romId) => _prefs.getString('emu_for_rom_$romId');
  Future<void> setEmulatorForGame(int romId, String? emulatorId) => emulatorId == null
      ? _prefs.remove('emu_for_rom_$romId')
      : _prefs.setString('emu_for_rom_$romId', emulatorId);

  /// Two-screen devices: whether the emulator gets the second screen for
  /// this game (true), Console Cabinet's companion keeps it (false), or the
  /// console decides (null: DS, 3DS and Wii U give it to the emulator).
  bool? secondScreenForGame(int romId) => _prefs.getBool('dual_for_rom_$romId');
  Future<void> setSecondScreenForGame(int romId, bool? v) =>
      v == null ? _prefs.remove('dual_for_rom_$romId') : _prefs.setBool('dual_for_rom_$romId', v);

  /// Emulators and apps the user added for consoles on this device.
  List<UserEmulator> get userEmulators {
    final raw = _prefs.getString('user_emulators');
    if (raw == null) return const [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map((m) => UserEmulator.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> setUserEmulators(List<UserEmulator> list) =>
      _prefs.setString('user_emulators', jsonEncode([for (final u in list) u.toJson()]));

  /// How console lists are ordered: A to Z by name (default) or by launch year.
  ConsoleSort get consoleSort => ConsoleSort.byName(_prefs.getString('console_sort'));
  Future<void> setConsoleSort(ConsoleSort v) => _prefs.setString('console_sort', v.name);

  /// Android, two-screen devices: show Console Cabinet's companion screen
  /// on the second display (and hand it to emulators for two-screen consoles).
  bool get useSecondScreen => _prefs.getBool('second_screen') ?? true;
  Future<void> setUseSecondScreen(bool v) => _prefs.setBool('second_screen', v);

  /// User files (by id) and official firmware ("fw:<id>") the user brought in
  /// through Console Cabinet on this device. The readiness scan counts them
  /// where it can't look inside an emulator's own storage (Android).
  Set<String> get placedFiles => {...?_prefs.getStringList('placed_files')};
  Future<void> markPlaced(String id) {
    final all = placedFiles..add(id);
    return _prefs.setStringList('placed_files', all.toList());
  }

  /// Windows: where each PC store lives (steam, gog, epic). Null until found or chosen.
  String? pcFolder(String store) => _prefs.getString('pc_folder_$store');
  Future<void> setPcFolder(String store, String? path) =>
      path == null ? _prefs.remove('pc_folder_$store') : _prefs.setString('pc_folder_$store', path);

  /// The user said they don't use this store: don't ask for its folder again.
  bool pcSkipped(String store) => _prefs.getBool('pc_skip_$store') ?? false;
  Future<void> setPcSkipped(String store, bool v) => _prefs.setBool('pc_skip_$store', v);

  /// Cover art already looked up for PC games, keyed "store:id". An empty value
  /// means none was found.
  Map<String, String> get pcArt {
    final raw = _prefs.getString('pc_art');
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
    } catch (_) {
      return {};
    }
  }

  Future<void> setPcArt(Map<String, String> art) => _prefs.setString('pc_art', jsonEncode(art));

  Map<String, InstalledRecord> get installed {
    final raw = _prefs.getString(_kInstalled);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, InstalledRecord.fromJson(v as Map<String, dynamic>)));
    } catch (_) {
      return {};
    }
  }

  Future<void> setInstalled(String emulatorId, InstalledRecord record) {
    final all = installed..[emulatorId] = record;
    return _prefs.setString(
        _kInstalled, jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))));
  }
}
