import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'romm_models.dart';

enum AuthMode { password, token }

/// Connection details for the user's own RomM server.
class RommConfig {
  RommConfig({
    required this.baseUrl,
    required this.authMode,
    this.username = '',
    this.password = '',
    this.token = '',
    this.trustSelfSigned = false,
  });

  final String baseUrl;
  final AuthMode authMode;
  final String username;
  final String password;
  final String token;

  /// Accept a self-signed certificate, for this server's host only.
  final bool trustSelfSigned;

  /// Accepts "192.168.1.5:8080", "romm.lan", "https://x/api/" etc.
  static String normalizeUrl(String raw) {
    var u = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (u.isEmpty) return u;
    if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) u = 'http://$u';
    if (u.toLowerCase().endsWith('/api')) u = u.substring(0, u.length - 4);
    return u.replaceAll(RegExp(r'/+$'), '');
  }
}

/// Per-console download settings, as in romm_to_esde_downloader's console settings.
/// The shape of a console's box art in game grids. Grid cells are square;
/// each cover keeps its console's shape and fits inside the cell.
enum CoverShape {
  portrait('3:4', 3 / 4),
  tall('4:5', 4 / 5),
  square('1:1', 1),
  landscape('4:3', 4 / 3),
  wide('16:9', 16 / 9);

  const CoverShape(this.label, this.ratio);
  final String label;

  /// Width over height.
  final double ratio;

  static CoverShape byName(String? v) => values.where((s) => s.name == v).firstOrNull ?? portrait;
}

class ConsoleConfig {
  ConsoleConfig(this.consoleId);

  factory ConsoleConfig.fromJson(String id, Map<String, dynamic> j) => ConsoleConfig(id)
    ..enabled = j['enabled'] as bool? ?? true
    ..folderName = j['folder'] as String?
    ..customDir = j['custom_dir'] as String?
    ..unzip = j['unzip'] as bool?
    ..deleteArchiveAfterExtract = j['delete_archive'] as bool? ?? true
    ..extractIntoGameFolder = j['game_folder'] as bool? ?? false
    ..platformIdOverride = j['platform_id'] as int?
    ..coverShape = CoverShape.byName(j['cover_shape'] as String?);

  final String consoleId;

  /// Shown on Home and in Library.
  bool enabled = true;

  /// Sub-folder name under the ROMs root; null uses the ES-DE default.
  String? folderName;

  /// A completely separate folder for this console; overrides [folderName].
  String? customDir;

  /// Extract archives after download; null uses the console's default.
  bool? unzip;
  bool deleteArchiveAfterExtract = true;

  /// Put single-file games in their own folder too.
  bool extractIntoGameFolder = false;

  /// Use this RomM platform instead of matching by slug.
  int? platformIdOverride;

  /// How this console's box art is shaped in game grids.
  CoverShape coverShape = CoverShape.portrait;

  Map<String, dynamic> toJson() => {
        if (coverShape != CoverShape.portrait) 'cover_shape': coverShape.name,
        'enabled': enabled,
        if (folderName != null) 'folder': folderName,
        if (customDir != null) 'custom_dir': customDir,
        if (unzip != null) 'unzip': unzip,
        'delete_archive': deleteArchiveAfterExtract,
        'game_folder': extractIntoGameFolder,
        if (platformIdOverride != null) 'platform_id': platformIdOverride,
      };
}

/// What the app put on disk for a ROM, so "installed" checks and deletes are exact.
class InstalledEntry {
  InstalledEntry(this.consoleId, this.dir, this.names);

  factory InstalledEntry.fromJson(Map<String, dynamic> j) => InstalledEntry(
        j['console'] as String? ?? '',
        j['dir'] as String? ?? '',
        (j['names'] as List? ?? const []).map((e) => '$e').toList(),
      );

  final String consoleId;
  final String dir;
  final List<String> names;

  Map<String, dynamic> toJson() => {'console': consoleId, 'dir': dir, 'names': names};
}

/// Saves the RomM connection (secrets in the OS keystore), the ROMs folder,
/// per-console settings and what has been downloaded.
class RommStore {
  RommStore._(this._prefs);

  static Future<RommStore> load() async => RommStore._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;
  final _secure = const FlutterSecureStorage();

  static const _kUrl = 'romm_url';
  static const _kLastUrl = 'romm_last_url';
  static const _kMode = 'romm_auth_mode';
  static const _kUser = 'romm_username';
  static const _kTrust = 'romm_trust_self_signed';
  static const _kRoot = 'roms_root';
  static const _kConsoles = 'romm_console_configs';
  static const _kInstalled = 'romm_installed';
  static const _kShowUnidentified = 'romm_show_unidentified';
  static const _kDeviceRoms = 'romm_device_roms';
  static const _kDeviceMisses = 'romm_device_misses';
  static const _sPass = 'romm_password';
  static const _sToken = 'romm_token';

  bool get hasServer => serverUrl.isNotEmpty;
  String get serverUrl => _prefs.getString(_kUrl) ?? '';

  /// The last server signed in to, kept after sign-out to prefill the form.
  String get lastUrl => _prefs.getString(_kLastUrl) ?? serverUrl;
  String get savedUsername => _prefs.getString(_kUser) ?? '';
  AuthMode get savedAuthMode => _prefs.getString(_kMode) == 'token' ? AuthMode.token : AuthMode.password;
  bool get savedTrust => _prefs.getBool(_kTrust) ?? false;

  Future<RommConfig?> config() async {
    if (!hasServer) return null;
    return RommConfig(
      baseUrl: serverUrl,
      authMode: savedAuthMode,
      username: savedUsername,
      password: await _secure.read(key: _sPass) ?? '',
      token: await _secure.read(key: _sToken) ?? '',
      trustSelfSigned: savedTrust,
    );
  }

  Future<void> save(RommConfig c) async {
    await _prefs.setString(_kUrl, c.baseUrl);
    await _prefs.setString(_kLastUrl, c.baseUrl);
    await _prefs.setString(_kMode, c.authMode.name);
    await _prefs.setString(_kUser, c.username);
    await _prefs.setBool(_kTrust, c.trustSelfSigned);
    await _secure.write(key: _sPass, value: c.password);
    await _secure.write(key: _sToken, value: c.token);
  }

  /// Forgets the credentials but keeps the address and username for next sign-in.
  Future<void> signOut() async {
    await _prefs.remove(_kUrl);
    await _secure.delete(key: _sPass);
    await _secure.delete(key: _sToken);
  }

  // ------------------------------------------------------------------ storage

  /// ES-DE's ROM directory when ES-DE is set up on this device (see EsDe).
  String? esdeRomsRoot;

  /// True once a ROMs folder is chosen here, or ES-DE already has one.
  bool get hasRomsRoot => (_prefs.getString(_kRoot) ?? '').isNotEmpty || esdeRomsRoot != null;

  /// The ROMs folder came from ES-DE's settings, not a choice made in this app.
  bool get romsRootFromEsde => (_prefs.getString(_kRoot) ?? '').isEmpty && esdeRomsRoot != null;

  /// Root of the ES-DE style ROMs folder; each console gets a sub-folder.
  /// A folder chosen in this app wins, then ES-DE's own, then ES-DE's default.
  String get romsRoot {
    final saved = _prefs.getString(_kRoot);
    if (saved != null && saved.isNotEmpty) return saved;
    if (esdeRomsRoot != null) return esdeRomsRoot!;
    if (Platform.isAndroid) return '/storage/emulated/0/ROMs';
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
    return p.join(home, 'ROMs');
  }

  Future<void> setRomsRoot(String path) => _prefs.setString(_kRoot, path);

  // ------------------------------------------------------------------ library

  bool get showUnidentified => _prefs.getBool(_kShowUnidentified) ?? false;
  Future<void> setShowUnidentified(bool v) => _prefs.setBool(_kShowUnidentified, v);

  Map<String, dynamic> _readMap(String key) {
    try {
      final raw = _prefs.getString(key);
      return raw == null ? {} : (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {
      return {};
    }
  }

  /// Decoded once: screens read console settings for every tile they draw.
  Map<String, dynamic>? _consolesCache;
  Map<String, dynamic> get _consoles => _consolesCache ??= _readMap(_kConsoles);

  /// A fresh copy of a console's settings; change it, then [saveConsole].
  ConsoleConfig console(String id) {
    final j = _consoles[id];
    return j is Map ? ConsoleConfig.fromJson(id, j.cast<String, dynamic>()) : ConsoleConfig(id);
  }

  Future<void> saveConsole(ConsoleConfig c) {
    _consoles[c.consoleId] = c.toJson();
    return _prefs.setString(_kConsoles, jsonEncode(_consoles));
  }

  // ------------------------------------------------------------------ downloads

  Map<int, InstalledEntry>? _installedCache;

  Map<int, InstalledEntry> get installed => _installedCache ??= {
        for (final e in _readMap(_kInstalled).entries)
          if (int.tryParse(e.key) != null && e.value is Map)
            int.parse(e.key): InstalledEntry.fromJson((e.value as Map).cast<String, dynamic>()),
      };

  InstalledEntry? installedFor(int romId) => installed[romId];

  Future<void> _saveInstalled() => _prefs.setString(
      _kInstalled, jsonEncode({for (final e in installed.entries) '${e.key}': e.value.toJson()}));

  Future<void> putInstalled(int romId, InstalledEntry e) {
    installed[romId] = e;
    return _saveInstalled();
  }

  Future<void> removeInstalled(int romId) {
    installed.remove(romId);
    return _saveInstalled();
  }

  static const _kHistory = 'download_history';

  /// The Downloads list as it was last saved: kept until the user clears it.
  List<Map<String, dynamic>> get downloadHistory {
    try {
      final raw = _prefs.getString(_kHistory);
      if (raw == null) return const [];
      return (jsonDecode(raw) as List).whereType<Map>().map((m) => m.cast<String, dynamic>()).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveDownloadHistory(List<Map<String, dynamic>> jobs) =>
      jobs.isEmpty ? _prefs.remove(_kHistory) : _prefs.setString(_kHistory, jsonEncode(jobs));

  // ------------------------------------------------------------------ device library

  /// RomM details (name, cover, file) of games found on this device, by rom
  /// id, so the Library shows them without asking the server again.
  Map<int, Rom> get deviceRoms => {
        for (final e in _readMap(_kDeviceRoms).entries)
          if (int.tryParse(e.key) != null && e.value is Map)
            int.parse(e.key): Rom.fromHistoryJson((e.value as Map).cast<String, dynamic>()),
      };

  Future<void> saveDeviceRoms(Map<int, Rom> roms) => _prefs.setString(
      _kDeviceRoms, jsonEncode({for (final e in roms.entries) '${e.key}': e.value.toHistoryJson()}));

  /// Local files ("console|name", lower case) RomM had no match for; not
  /// searched again until the user refreshes the Library.
  Set<String> get deviceMisses => {...?_prefs.getStringList(_kDeviceMisses)};
  Future<void> saveDeviceMisses(Set<String> v) => _prefs.setStringList(_kDeviceMisses, v.toList());

  /// True when files for [rom] appear in the folder listing (by record, else by file name).
  bool isInstalled(Rom rom, Set<String> names) {
    final e = installedFor(rom.id);
    if (e != null && e.names.any((n) => names.contains(n.toLowerCase()))) return true;
    final fs = rom.fsName.toLowerCase();
    final stem = rom.fsNameNoExt.toLowerCase();
    return names.contains(fs) ||
        names.contains(stem) ||
        names.any((n) => (n.contains('.') ? n.substring(0, n.lastIndexOf('.')) : n) == stem);
  }
}
