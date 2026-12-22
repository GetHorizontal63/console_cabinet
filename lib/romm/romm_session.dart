import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;

import '../models/catalog.dart';
import 'device_library.dart';
import 'game_keys.dart';
import 'romm_client.dart';
import 'romm_models.dart';
import 'romm_store.dart';

/// Everything about the connected RomM library that screens share: the
/// signed-in user, platforms, which console is which platform, what is on the
/// device, and an image cache that uses the same connection rules as the API.
/// Ported from romm_to_esde_downloader's AppContainer.
class RommSession extends ChangeNotifier {
  RommSession(this.store, this._catalog) {
    device = DeviceLibrary(this);
  }

  /// The games in this device's console folders, matched to RomM.
  late final DeviceLibrary device;

  final RommStore store;
  final Catalog Function() _catalog;

  RommClient? client;
  CacheManager? images;
  RommUser? user;
  String? serverVersion;
  List<RommPlatform> platforms = const [];
  DeviceIndex index = const DeviceIndex();

  /// Last session error at startup (server unreachable and so on).
  String? sessionError;
  bool refreshing = false;

  /// Bumped by every manual refresh; screens re-fetch their games when it changes.
  int libraryVersion = 0;

  bool get connected => client != null;
  Catalog get catalog => _catalog();

  /// Catalog consoles that can hold RomM games.
  List<Console> get consoles => catalog.consoles.where((c) => c.romm != null).toList();

  Console? consoleById(String id) => catalog.consoles.where((c) => c.id == id).firstOrNull;

  void use(RommClient? c) {
    client?.close();
    images?.dispose();
    client = c;
    images = c == null
        ? null
        : CacheManager(Config(
            'romm_images',
            stalePeriod: const Duration(days: 30),
            maxNrOfCacheObjects: 5000,
            fileService: HttpFileService(httpClient: c.httpClient),
          ));
    user = null;
    platforms = const [];
    serverVersion = null;
    notifyListeners();
  }

  /// Loads the user and platforms. Throws [RommException] (401 = signed out).
  Future<void> refreshSession() async {
    final c = client;
    if (c == null) return;
    user = await c.me();
    platforms = await c.platforms();
    serverVersion ??= await c.heartbeat().catchError((_) => '');
    sessionError = null;
    notifyListeners();
  }

  /// Manual refresh: user, platforms, device folders, and open screens. Returns the error, if any.
  Future<Object?> refreshLibrary() async {
    if (refreshing) return null;
    refreshing = true;
    notifyListeners();
    Object? error;
    try {
      await refreshSession();
    } catch (e) {
      error = e;
    } finally {
      await rescan();
      libraryVersion++;
      refreshing = false;
      notifyListeners();
    }
    return error;
  }

  /// Call after changing console settings, the ROMs folder or library options:
  /// screens redraw and the device folders are scanned again.
  Future<void> settingsChanged() async {
    notifyListeners();
    await rescan();
  }

  /// Library filter shared by the console grid and each console's game
  /// list: only what's in the ROM folders on this device.
  bool onDeviceOnly = false;

  void setOnDeviceOnly(bool v) {
    if (v == onDeviceOnly) return;
    onDeviceOnly = v;
    notifyListeners();
  }

  /// Entries in a console's ROM folder on this device.
  int localCount(String consoleId) => index.byConsole[consoleId]?.length ?? 0;

  void setUser(RommUser u) {
    user = u;
    notifyListeners();
  }

  // ------------------------------------------------------------------ mapping

  /// Every RomM platform that holds a console's games. RomM makes one
  /// platform per folder, and a library often has several for one console
  /// ("genesis", "megadrive", "megadrivejp", "SEGA Genesis"), so they are all
  /// read together. The one picked in console settings, if any, replaces
  /// them. Biggest first. Case and punctuation are ignored ("switch-2" =
  /// "switch2", "Game Boy" = "gameboy").
  ///
  /// A slug or folder (fs_slug) equal to one of the console's RomM slugs or
  /// its ES-DE folder matches, and so does an equal name. So does a platform
  /// whose slug, folder or name *contains* one of them (regional folders
  /// like "megadrivejp" and "snesna", folders RomM kept as named), but only
  /// for the console it fits most closely, so "Game Boy Advance" goes to the
  /// GBA, not the Game Boy. Hidden folders (".oldswitch") are skipped.
  List<RommPlatform> platformsFor(Console c, [List<RommPlatform>? all]) => _mapping(all ?? platforms)[c.id] ?? const [];

  /// The main platform of a console: the one with the most games.
  RommPlatform? platformFor(Console c, [List<RommPlatform>? all]) => platformsFor(c, all).firstOrNull;

  /// Games on the server for a console, across all its platforms.
  int romCountFor(Console c) => platformsFor(c).fold(0, (a, x) => a + x.romCount);

  List<RommPlatform>? _mappedList;
  Object? _mappedCatalog;
  String? _mappedSig;
  Map<String, List<RommPlatform>> _mapped = const {};

  Map<String, List<RommPlatform>> _mapping(List<RommPlatform> list) {
    final sig = [
      for (final c in consoles) '${c.id}:${store.console(c.id).platformIdOverride}',
    ].join(',');
    if (identical(list, _mappedList) && identical(catalog, _mappedCatalog) && sig == _mappedSig) return _mapped;

    final usable = list.where((x) => !x.fsSlug.startsWith('.')).toList();
    // Best score per platform across all consoles, for partial matches.
    final bestFor = <int, int>{};
    for (final x in usable) {
      for (final c in consoles) {
        final sc = _score(c, x);
        if (sc > (bestFor[x.id] ?? 0)) bestFor[x.id] = sc;
      }
    }
    final out = <String, List<RommPlatform>>{};
    for (final c in consoles) {
      final override = store.console(c.id).platformIdOverride;
      final picked = override == null ? null : list.where((x) => x.id == override).firstOrNull;
      if (picked != null) {
        out[c.id] = [picked];
        continue;
      }
      final mine = [
        for (final x in usable)
          if (_score(c, x) case final sc when sc >= _exactName || (sc > 0 && sc >= (bestFor[x.id] ?? 0))) x,
      ]..sort((a, b) => b.romCount.compareTo(a.romCount));
      out[c.id] = mine;
    }
    _mappedList = list;
    _mappedCatalog = catalog;
    _mappedSig = sig;
    return _mapped = out;
  }

  static const _exactSlug = 1000;
  static const _exactName = 900;

  /// How well RomM platform [x] fits console [c]: 0 none, 1–100 contained
  /// (longer, closer matches score higher), [_exactName], [_exactSlug].
  int _score(Console c, RommPlatform x) {
    final romm = c.romm;
    if (romm == null) return 0;
    final keys = {for (final k in [...romm.slugs, romm.folder]) _norm(k)}..remove('');
    final names = {_norm(c.name), ...keys}..remove('');
    final slugs = {_norm(x.slug), _norm(x.fsSlug)}..remove('');
    final name = _norm(x.name);
    if (slugs.any(keys.contains)) return _exactSlug;
    if (names.contains(name)) return _exactName;
    var best = 0;
    for (final field in {...slugs, name}) {
      if (field.isEmpty) continue;
      for (final k in names) {
        // Short codes ("gc", "md", "nes") would match inside unrelated names.
        if (k.length < 4 || !field.contains(k)) continue;
        final sc = (100 * k.length / field.length).ceil().clamp(1, 99).toInt();
        if (sc > best) best = sc;
      }
    }
    return best;
  }

  /// RomM platforms with games that no console picked up, for the library
  /// to point out (and console settings to fix by hand).
  List<RommPlatform> get unmatchedPlatforms {
    final used = {for (final c in consoles) ...platformsFor(c).map((x) => x.id)};
    return platforms.where((x) => x.romCount > 0 && !used.contains(x.id)).toList();
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Console? consoleForPlatform(int platformId) =>
      consoles.where((c) => platformsFor(c).any((x) => x.id == platformId)).firstOrNull;

  /// Platform ids of enabled consoles.
  Set<int> get enabledPlatformIds => {
        for (final c in consoles)
          if (store.console(c.id).enabled) ...platformsFor(c).map((x) => x.id),
      };

  // ------------------------------------------------------------------ folders

  String defaultFolder(Console c) => c.romm?.folder ?? c.id;

  /// The folder a console's games go into: the one set in console settings,
  /// else its ES-DE folder, else (when that doesn't exist yet) any spelling
  /// of it already on disk, e.g. "switch2" for "switch-2".
  String folderFor(Console c) {
    final cfg = store.console(c.id);
    if (cfg.customDir != null) return cfg.customDir!;
    if (cfg.folderName != null) return p.join(store.romsRoot, cfg.folderName!);
    final main = p.join(store.romsRoot, defaultFolder(c));
    try {
      if (Directory(main).existsSync()) return main;
      for (final alt in [...?c.romm?.slugs]) {
        final dir = p.join(store.romsRoot, alt);
        if (Directory(dir).existsSync()) return dir;
      }
    } catch (_) {
      // Unreadable root: fall back to the ES-DE folder.
    }
    return main;
  }

  bool unzipFor(Console c) => store.console(c.id).unzip ?? c.romm?.unzip ?? false;

  /// Scans every console folder once and indexes entries by normalised title.
  Future<void> rescan() async {
    final byConsole = <String, Set<String>>{};
    final keys = <String, Set<String>>{};
    final files = <String, List<DeviceFile>>{};
    for (final c in consoles) {
      final dir = Directory(folderFor(c));
      try {
        if (!await dir.exists()) continue;
        final names = <String>{};
        final list = <DeviceFile>[];
        await for (final e in dir.list(followLinks: false)) {
          final name = p.basename(e.path);
          if (name.startsWith('.') || name.toLowerCase().endsWith('.part')) continue;
          names.add(name.toLowerCase());
          list.add(DeviceFile(name, isDir: e is Directory));
          final k = GameKeys.key(name, stripExtension: e is! Directory);
          if (k.length >= 3) keys.putIfAbsent(k, () => {}).add(c.id);
        }
        byConsole[c.id] = names;
        files[c.id] = list;
      } catch (_) {
        // Unreadable folder (permission not granted yet): treat as empty.
      }
    }
    index = DeviceIndex(byConsole: byConsole, keyConsoles: keys, files: files);
    notifyListeners();
  }

  /// Whether a game (any version) is on this console, and which other consoles have the same title.
  Ownership ownership(List<Rom> versions, String? consoleId) {
    if (versions.isEmpty) return Ownership.none;
    final names = index.namesIn(consoleId);
    final exact = store.isInstalled(versions.first, names);
    final anyVersion = exact || versions.skip(1).any((v) => store.isInstalled(v, names));
    final consolesWithIt = <String>{
      for (final k in versions.expand(GameKeys.keysFor)) ...?index.keyConsoles[k],
    };
    final elsewhere = consoles.map((c) => c.id).where((id) => consolesWithIt.contains(id) && id != consoleId).toList();
    return Ownership(exact, anyVersion || (consoleId != null && consolesWithIt.contains(consoleId)), elsewhere);
  }

  /// Unidentified games are hidden unless the user opts in, except on
  /// platforms RomM itself couldn't identify (a folder it doesn't know, like
  /// "SEGA Genesis"): there no game can be identified, and hiding them would
  /// leave the console empty.
  ///
  /// ES-DE's systeminfo.txt, which it puts in every system folder, is never
  /// a game: RomM lists it as one, so it's dropped here.
  bool shown(Rom r) {
    if (r.fsName.toLowerCase() == 'systeminfo.txt') return false;
    if (r.identified || store.showUnidentified) return true;
    final pl = platforms.where((x) => x.id == r.platformId).firstOrNull;
    return pl != null && !pl.identified;
  }

  // ------------------------------------------------------------------ artwork

  String? coverFor(Rom r) => client?.resolveAsset(r.coverPath) ?? r.coverUrl;

  String? avatarUrl() => client?.resolveAsset(user?.avatarPath);

  /// RomM's own platform artwork, in the order RomM's web UI tries it:
  /// fs_slug.svg, fs_slug.ico, slug.svg, slug.ico, then default.ico.
  List<String> platformIconUrls(Console c) {
    final base = client?.config.baseUrl;
    if (base == null) return const [];
    final pl = platformFor(c);
    final slugs = <String>{
      for (final s in [pl?.fsSlug, pl?.slug, ...?c.romm?.slugs, if (c.id == 'steam') 'win'])
        if (s != null && s.isNotEmpty) s.toLowerCase(),
    };
    return [
      for (final s in slugs) ...['$base/assets/platforms/$s.svg', '$base/assets/platforms/$s.ico'],
      '$base/assets/platforms/default.ico',
    ];
  }

  Future<File> imageFile(String url) {
    final cache = images;
    if (cache == null) return Future.error(StateError('Not connected'));
    return cache.getSingleFile(url, headers: client!.headersFor(url));
  }
}
