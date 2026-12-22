import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path/path.dart' as p;

import '../models/catalog.dart';
import 'game_keys.dart';
import 'romm_client.dart';
import 'romm_models.dart';
import 'romm_store.dart';

/// Everything about the connected RomM library that screens share: the
/// signed-in user, platforms, which console is which platform, what is on the
/// device, and an image cache that uses the same connection rules as the API.
/// Ported from romm_to_esde_downloader's AppContainer.
class RommSession extends ChangeNotifier {
  RommSession(this.store, this._catalog);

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

  /// Which RomM platform backs a console: the one picked in console settings,
  /// else the RomM platform that matches it best. Case and punctuation are
  /// ignored ("switch-2" = "switch2", "Game Boy" = "gameboy").
  ///
  /// A slug or folder (fs_slug) equal to one of the console's RomM slugs or
  /// its ES-DE folder is the strongest match, then an equal name. Failing
  /// that, a platform whose slug, folder or name *contains* one of them
  /// counts, for servers whose folders RomM didn't recognise and kept as
  /// named ("Nintendo - Super Nintendo Entertainment System"). A contained
  /// match goes to whichever console it fits most closely, so "Game Boy
  /// Advance" goes to the GBA, not the Game Boy. When several platforms
  /// match, the one with games wins, then the one with the most.
  RommPlatform? platformFor(Console c, [List<RommPlatform>? all]) => _mapping(all ?? platforms)[c.id];

  List<RommPlatform>? _mappedList;
  Object? _mappedCatalog;
  String? _mappedSig;
  Map<String, RommPlatform?> _mapped = const {};

  Map<String, RommPlatform?> _mapping(List<RommPlatform> list) {
    final sig = [
      for (final c in consoles) '${c.id}:${store.console(c.id).platformIdOverride}',
    ].join(',');
    if (identical(list, _mappedList) && identical(catalog, _mappedCatalog) && sig == _mappedSig) return _mapped;

    // Best contained-match score per platform across all consoles.
    final bestFor = <int, int>{};
    for (final x in list) {
      for (final c in consoles) {
        final sc = _score(c, x);
        if (sc > (bestFor[x.id] ?? 0)) bestFor[x.id] = sc;
      }
    }
    final out = <String, RommPlatform?>{};
    for (final c in consoles) {
      final override = store.console(c.id).platformIdOverride;
      final picked = override == null ? null : list.where((x) => x.id == override).firstOrNull;
      if (picked != null) {
        out[c.id] = picked;
        continue;
      }
      RommPlatform? best;
      var bestRank = -1;
      for (final x in list) {
        final sc = _score(c, x);
        if (sc == 0) continue;
        // A partial match only counts for the console it fits best.
        if (sc < _exactName && sc < (bestFor[x.id] ?? 0)) continue;
        final rank = (x.romCount > 0 ? 10000 : 0) + sc;
        if (rank > bestRank || (rank == bestRank && best != null && x.romCount > best.romCount)) {
          best = x;
          bestRank = rank;
        }
      }
      out[c.id] = best;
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
    final used = {for (final c in consoles) platformFor(c)?.id};
    return platforms.where((x) => x.romCount > 0 && !used.contains(x.id)).toList();
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Console? consoleForPlatform(int platformId) =>
      consoles.where((c) => platformFor(c)?.id == platformId).firstOrNull;

  /// Platform ids of enabled consoles.
  Set<int> get enabledPlatformIds => {
        for (final c in consoles)
          if (store.console(c.id).enabled && platformFor(c) != null) platformFor(c)!.id,
      };

  // ------------------------------------------------------------------ folders

  String defaultFolder(Console c) => c.romm?.folder ?? c.id;

  /// The folder a console's games go into.
  String folderFor(Console c) {
    final cfg = store.console(c.id);
    if (cfg.customDir != null) return cfg.customDir!;
    return p.join(store.romsRoot, cfg.folderName ?? defaultFolder(c));
  }

  bool unzipFor(Console c) => store.console(c.id).unzip ?? c.romm?.unzip ?? false;

  /// Scans every console folder once and indexes entries by normalised title.
  Future<void> rescan() async {
    final byConsole = <String, Set<String>>{};
    final keys = <String, Set<String>>{};
    for (final c in consoles) {
      final dir = Directory(folderFor(c));
      try {
        if (!await dir.exists()) continue;
        final names = <String>{};
        await for (final e in dir.list(followLinks: false)) {
          final name = p.basename(e.path);
          if (name.startsWith('.') || name.toLowerCase().endsWith('.part')) continue;
          names.add(name.toLowerCase());
          final k = GameKeys.key(name, stripExtension: e is! Directory);
          if (k.length >= 3) keys.putIfAbsent(k, () => {}).add(c.id);
        }
        byConsole[c.id] = names;
      } catch (_) {
        // Unreadable folder (permission not granted yet): treat as empty.
      }
    }
    index = DeviceIndex(byConsole: byConsole, keyConsoles: keys);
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

  /// Unidentified games are hidden unless the user opts in.
  bool shown(Rom r) => r.identified || store.showUnidentified;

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
