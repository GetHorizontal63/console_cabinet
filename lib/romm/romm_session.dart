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

  void setUser(RommUser u) {
    user = u;
    notifyListeners();
  }

  // ------------------------------------------------------------------ mapping

  /// Which RomM platform backs a console: the one picked in console settings,
  /// else every RomM platform whose slug, folder (fs_slug) or name matches the
  /// console's RomM slugs, its ES-DE folder or its name. Case and punctuation
  /// are ignored ("switch-2" = "switch2", "Game Boy" = "gameboy"). When several
  /// match, the one with the most games wins, so an empty duplicate folder on
  /// the server can't hide the real one.
  RommPlatform? platformFor(Console c, [List<RommPlatform>? all]) {
    final list = all ?? platforms;
    final override = store.console(c.id).platformIdOverride;
    if (override != null) {
      final m = list.where((x) => x.id == override).firstOrNull;
      if (m != null) return m;
    }
    final romm = c.romm;
    if (romm == null) return null;
    final keys = {for (final k in [...romm.slugs, romm.folder]) _norm(k)};
    final names = {_norm(c.name), ...romm.slugs.map(_norm)};
    RommPlatform? best;
    var bestRank = -1;
    for (final x in list) {
      final bySlug = keys.contains(_norm(x.slug)) || keys.contains(_norm(x.fsSlug));
      final byName = names.contains(_norm(x.name));
      if (!bySlug && !byName) continue;
      // Games first, then a slug/folder match over a name-only match.
      final rank = (x.romCount > 0 ? 2 : 0) + (bySlug ? 1 : 0);
      if (rank > bestRank || (rank == bestRank && best != null && x.romCount > best.romCount)) {
        best = x;
        bestRank = rank;
      }
    }
    return best;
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
