import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/catalog.dart';
import 'game_keys.dart';
import 'romm_models.dart';
import 'romm_session.dart';
import 'romm_store.dart';

/// A game in one of this device's console folders, with its RomM details
/// once they're found.
class DeviceGame {
  const DeviceGame(this.console, this.file, this.rom, {this.pending = false});
  final Console console;
  final DeviceFile file;

  /// The matching RomM game; null when RomM has none (or isn't connected).
  final Rom? rom;

  /// Still being looked up.
  final bool pending;

  String get title => rom?.name ?? cleanGameTitle(file.name, extension: file.isDir ? '' : _ext(file.name));

  static String _ext(String name) {
    final e = p.extension(name);
    return e.length > 1 && e.length <= 6 ? e.substring(1) : '';
  }
}

/// The RomM game among [candidates] that [file] is: the same file name
/// first, then the same normalised title. Null when none fits.
Rom? matchDeviceFile(DeviceFile file, Iterable<Rom> candidates) {
  final lower = file.lower;
  final stem = file.isDir ? lower : p.withoutExtension(lower);
  for (final r in candidates) {
    if (r.fsName.toLowerCase() == lower || r.fsNameNoExt.toLowerCase() == stem) return r;
  }
  final k = file.key;
  if (k.length < 3) return null;
  final hits = candidates.where((r) => GameKeys.keysFor(r).contains(k)).toList()..sort(GameKeys.compareVersions);
  return hits.firstOrNull;
}

/// Files in a console folder that are never games (ES-DE's notes, art,
/// saves, partial downloads).
bool isGameFile(DeviceFile f) {
  final n = f.lower;
  if (n.startsWith('.') || n.endsWith('.part')) return false;
  if (f.isDir) return !const {'media', 'images', 'videos', 'manuals', 'saves', 'states'}.contains(n);
  if (n == 'systeminfo.txt' || n == 'gamelist.xml' || n == 'metadata.txt') return false;
  return !const {'.txt', '.xml', '.nfo', '.jpg', '.jpeg', '.png', '.webp', '.sav', '.srm', '.state', '.log'}
      .contains(p.extension(n));
}

/// The games on this device, built from the console folders only: nothing
/// is listed from the server. Games Console Cabinet downloaded are known by
/// id; every other file is looked up once with a short RomM search, and the
/// match is remembered (as a download record, so playing and "on device"
/// work for it too). Lookups run a few at a time and the list fills in as
/// they finish; the next visit reads everything from what was saved.
class DeviceLibrary extends ChangeNotifier {
  DeviceLibrary(this.session);
  final RommSession session;

  List<DeviceGame> games = const [];
  bool loading = false;
  DeviceIndex? _index;
  Object? _client;
  Future<void>? _running;

  List<DeviceGame> gamesFor(String consoleId) => [for (final g in games) if (g.console.id == consoleId) g];

  /// Loads when the device folders or the connection changed since the last load.
  void ensure() {
    if (identical(_index, session.index) && identical(_client, session.client)) return;
    _index = session.index;
    _client = session.client;
    scheduleMicrotask(load);
  }

  /// Reads the folders again and, with [retry], searches RomM again for
  /// files it had no match for before.
  Future<void> refresh({bool retry = true}) async {
    if (retry) await session.store.saveDeviceMisses({});
    await session.rescan();
    _index = session.index;
    _client = session.client;
    await load();
  }

  Future<void> load() => _running ??= _load().whenComplete(() => _running = null);

  Future<void> _load() async {
    final store = session.store;
    final api = session.client;
    final roms = store.deviceRoms;
    final misses = store.deviceMisses;

    // Console id + lower-case file name -> rom id, from download records.
    final linked = <String, int>{};
    for (final e in store.installed.entries) {
      for (final n in e.value.names) {
        linked['${e.value.consoleId}|${p.basename(n).toLowerCase()}'] = e.key;
      }
    }

    final list = <DeviceGame>[];
    final byId = <int, List<int>>{}; // rom id -> indexes in list waiting for it
    final search = <int>[]; // indexes in list to search for
    for (final c in session.consoles) {
      if (!store.console(c.id).enabled) continue;
      final seen = <String>{};
      for (final f in session.index.files[c.id] ?? const <DeviceFile>[]) {
        if (!isGameFile(f)) continue;
        // .cue + .bin, disc folders and the like: one game per title.
        final k = f.key.isEmpty ? f.lower : f.key;
        if (!seen.add(k)) continue;
        final id = linked['${c.id}|${f.lower}'];
        if (id != null && roms[id] != null) {
          list.add(DeviceGame(c, f, roms[id]));
        } else if (id != null && api != null) {
          byId.putIfAbsent(id, () => []).add(list.length);
          list.add(DeviceGame(c, f, null, pending: true));
        } else if (api != null && !misses.contains('${c.id}|${f.lower}')) {
          search.add(list.length);
          list.add(DeviceGame(c, f, null, pending: true));
        } else {
          list.add(DeviceGame(c, f, null));
        }
      }
    }
    _publish(list, loading: byId.isNotEmpty || search.isNotEmpty);
    if (api == null || (byId.isEmpty && search.isEmpty)) {
      await _save(roms, list, misses);
      return;
    }

    var done = 0;
    void finished() {
      if (++done % 6 == 0) _publish(list, loading: true);
    }

    await _pool<MapEntry<int, List<int>>>(byId.entries.toList(), (e) async {
      Rom? r;
      try {
        r = await api.rom(e.key);
        roms[e.key] = r;
      } catch (_) {}
      for (final i in e.value) {
        list[i] = DeviceGame(list[i].console, list[i].file, r);
      }
      finished();
    });

    await _pool<int>(search, (i) async {
      final g = list[i];
      final ids = [for (final x in session.platformsFor(g.console)) x.id];
      Rom? hit;
      var asked = false;
      if (ids.isNotEmpty) {
        try {
          final page = await api.roms(platformIds: ids, search: g.title, limit: 12);
          asked = true;
          hit = matchDeviceFile(g.file, page.items);
        } catch (_) {}
      }
      if (hit != null) {
        roms[hit.id] = hit;
        // Remember the link, so the game plays and shows as on this device.
        if (store.installedFor(hit.id) == null) {
          await store.putInstalled(hit.id, InstalledEntry(g.console.id, session.folderFor(g.console), [g.file.name]));
        }
      } else if (asked) {
        misses.add('${g.console.id}|${g.file.lower}');
      }
      list[i] = DeviceGame(g.console, g.file, hit);
      finished();
    });

    _publish(list, loading: false);
    await _save(roms, list, misses);
  }

  void _publish(List<DeviceGame> list, {required bool loading}) {
    games = [...list]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    this.loading = loading;
    notifyListeners();
  }

  /// Keeps only what's still on the device.
  Future<void> _save(Map<int, Rom> roms, List<DeviceGame> list, Set<String> misses) async {
    final used = {for (final g in list) if (g.rom != null) g.rom!.id};
    await session.store.saveDeviceRoms({for (final e in roms.entries) if (used.contains(e.key)) e.key: e.value});
    final here = {for (final g in list) '${g.console.id}|${g.file.lower}'};
    await session.store.saveDeviceMisses(misses.where(here.contains).toSet());
  }

  static Future<void> _pool<T>(List<T> items, Future<void> Function(T) task, {int workers = 6}) async {
    var next = 0;
    Future<void> worker() async {
      while (next < items.length) {
        final item = items[next++];
        try {
          await task(item);
        } catch (_) {}
      }
    }

    await Future.wait([for (var i = 0; i < workers; i++) worker()]);
  }
}
