import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import 'settings.dart';

/// The PC stores Console Cabinet can launch games from (Windows only).
enum PcStore {
  steam('Steam', 'Steam folder', 'The folder Steam is installed in (it holds steamapps).'),
  gog('GOG', 'GOG games folder', 'The folder your GOG games are installed in, for example C:\\GOG Games.'),
  epic('Epic', 'Epic manifests folder',
      'Epic keeps its list of installed games in ProgramData\\Epic\\EpicGamesLauncher\\Data\\Manifests.');

  const PcStore(this.label, this.folderLabel, this.folderHelp);
  final String label;
  final String folderLabel;
  final String folderHelp;

  static PcStore? byName(String? n) => values.where((s) => s.name == n).firstOrNull;
}

/// An installed PC game and how to start it.
class PcGame {
  PcGame({
    required this.store,
    required this.id,
    required this.title,
    required this.dir,
    this.localArt,
    this.lastPlayed,
    this.url,
    this.exe,
    this.args = const [],
    this.workingDir,
  });

  final PcStore store;
  final String id;
  final String title;
  final String dir;

  /// Cover art already on disk (Steam's library cache).
  final String? localArt;
  final DateTime? lastPlayed;

  /// Launch through the store's own link (Steam, Epic) ...
  final String? url;

  /// ... or straight from the game's executable (GOG).
  final String? exe;
  final List<String> args;
  final String? workingDir;

  String get key => '${store.name}:$id';
}

enum PcStoreState { found, missing, skipped }

/// Finds installed Steam, GOG and Epic games and starts them. Each store's
/// folder is checked at its default place (and in the registry) first; when it
/// isn't there the user is asked for it, or can say they don't use that store.
class PcLibrary extends ChangeNotifier {
  PcLibrary(this.settings);
  final Settings settings;

  static bool get supported => Platform.isWindows;

  List<PcGame> games = const [];
  bool scanning = false;
  bool scanned = false;
  final errors = <PcStore, String>{};
  final _art = <String, String>{};
  final _artPending = <String, Future<String?>>{};

  PcStoreState state(PcStore s) {
    if (settings.pcFolder(s.name) != null) return PcStoreState.found;
    return settings.pcSkipped(s.name) ? PcStoreState.skipped : PcStoreState.missing;
  }

  String? folder(PcStore s) => settings.pcFolder(s.name);

  /// Stores with no folder yet that the user hasn't opted out of.
  List<PcStore> get needsFolder => PcStore.values.where((s) => state(s) == PcStoreState.missing).toList();

  Future<void> setFolder(PcStore s, String path) async {
    await settings.setPcFolder(s.name, path);
    await settings.setPcSkipped(s.name, false);
    await scan();
  }

  Future<void> skip(PcStore s) async {
    await settings.setPcFolder(s.name, null);
    await settings.setPcSkipped(s.name, true);
    await scan();
  }

  /// Whether [path] looks like the right folder for [s].
  static bool validFolder(PcStore s, String path) => switch (s) {
        PcStore.steam => Directory(p.join(path, 'steamapps')).existsSync(),
        PcStore.gog || PcStore.epic => Directory(path).existsSync(),
      };

  /// Saves the default (or registry) folder of every store not set up yet.
  Future<void> detect() async {
    for (final s in PcStore.values) {
      if (settings.pcFolder(s.name) != null || settings.pcSkipped(s.name)) continue;
      final found = await _detect(s);
      if (found != null) await settings.setPcFolder(s.name, found);
    }
  }

  Future<String?> _detect(PcStore s) async {
    final candidates = <String>[];
    final pf86 = Platform.environment['ProgramFiles(x86)'] ?? r'C:\Program Files (x86)';
    final pf = Platform.environment['ProgramFiles'] ?? r'C:\Program Files';
    switch (s) {
      case PcStore.steam:
        final reg = await _regValue(r'HKCU\Software\Valve\Steam', 'SteamPath');
        if (reg != null) candidates.add(p.normalize(reg.replaceAll('/', r'\')));
        candidates.addAll([p.join(pf86, 'Steam'), p.join(pf, 'Steam')]);
      case PcStore.gog:
        candidates.addAll([r'C:\GOG Games', p.join(pf86, 'GOG Galaxy', 'Games'), p.join(pf, 'GOG Galaxy', 'Games')]);
        // Galaxy may install anywhere; its registry entries point at each game.
        final paths = await _gogRegistryPaths();
        if (paths.isNotEmpty) candidates.add(p.dirname(paths.first));
      case PcStore.epic:
        final data = Platform.environment['ProgramData'] ?? r'C:\ProgramData';
        candidates.add(p.join(data, 'Epic', 'EpicGamesLauncher', 'Data', 'Manifests'));
    }
    return candidates.where((c) => validFolder(s, c)).firstOrNull;
  }

  /// Re-reads every store. Errors are kept per store; one broken store never hides the others.
  Future<void> scan() async {
    if (!supported) return;
    scanning = true;
    notifyListeners();
    errors.clear();
    final all = <PcGame>[];
    for (final s in PcStore.values) {
      final dir = settings.pcFolder(s.name);
      if (dir == null) continue;
      try {
        all.addAll(switch (s) {
          PcStore.steam => await _steam(dir),
          PcStore.gog => await _gog(dir),
          PcStore.epic => await _epic(dir),
        });
      } catch (e) {
        errors[s] = '$e';
      }
    }
    all.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    games = all;
    scanning = false;
    scanned = true;
    notifyListeners();
  }

  // ------------------------------------------------------------------- steam

  static final _junk = RegExp(r'redistributable|steamworks common|proton|steam linux runtime|steamvr', caseSensitive: false);

  Future<List<PcGame>> _steam(String steamDir) async {
    final libs = <String>{p.normalize(steamDir)};
    final vdf = File(p.join(steamDir, 'steamapps', 'libraryfolders.vdf'));
    if (await vdf.exists()) {
      for (final m in RegExp(r'"path"\s+"([^"]*)"').allMatches(await vdf.readAsString())) {
        libs.add(p.normalize(m.group(1)!.replaceAll(r'\\', r'\')));
      }
    }
    final out = <PcGame>[];
    final seen = <String>{};
    for (final lib in libs) {
      final apps = Directory(p.join(lib, 'steamapps'));
      if (!await apps.exists()) continue;
      await for (final f in apps.list()) {
        final name = p.basename(f.path);
        if (f is! File || !name.startsWith('appmanifest_') || !name.endsWith('.acf')) continue;
        final acf = await f.readAsString();
        String? v(String k) => RegExp('"$k"\\s+"([^"]*)"', caseSensitive: false).firstMatch(acf)?.group(1);
        final id = v('appid');
        final title = v('name');
        if (id == null || title == null || id == '228980' || _junk.hasMatch(title) || !seen.add(id)) continue;
        final flags = int.tryParse(v('StateFlags') ?? '') ?? 4;
        if (flags & 4 == 0) continue; // not fully installed
        final played = int.tryParse(v('LastPlayed') ?? '') ?? 0;
        out.add(PcGame(
          store: PcStore.steam,
          id: id,
          title: title,
          dir: p.join(apps.path, 'common', v('installdir') ?? ''),
          localArt: await _steamArt(steamDir, id),
          lastPlayed: played > 0 ? DateTime.fromMillisecondsSinceEpoch(played * 1000) : null,
          url: 'steam://rungameid/$id',
        ));
      }
    }
    return out;
  }

  Future<String?> _steamArt(String steamDir, String id) async {
    final cache = p.join(steamDir, 'appcache', 'librarycache');
    final flat = File(p.join(cache, '${id}_library_600x900.jpg'));
    if (await flat.exists()) return flat.path;
    final dir = Directory(p.join(cache, id));
    if (!await dir.exists()) return null;
    try {
      await for (final f in dir.list(recursive: true)) {
        if (f is File && p.basename(f.path).startsWith('library_600x900')) return f.path;
      }
    } catch (_) {}
    return null;
  }

  // --------------------------------------------------------------------- gog

  Future<List<PcGame>> _gog(String root) async {
    final dirs = <String>{};
    final rootDir = Directory(root);
    if (await rootDir.exists()) {
      await for (final d in rootDir.list()) {
        if (d is Directory) dirs.add(p.normalize(d.path));
      }
    }
    for (final r in await _gogRegistryPaths()) {
      dirs.add(p.normalize(r));
    }
    final out = <PcGame>[];
    final seen = <String>{};
    for (final d in dirs) {
      final dir = Directory(d);
      if (!await dir.exists()) continue;
      await for (final f in dir.list()) {
        final name = p.basename(f.path);
        if (f is! File || !name.startsWith('goggame-') || !name.endsWith('.info')) continue;
        Map<String, dynamic> info;
        try {
          info = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        } catch (_) {
          continue;
        }
        final id = '${info['gameId'] ?? ''}';
        final rootId = '${info['rootGameId'] ?? id}';
        if (id.isEmpty || rootId != id || !seen.add(id)) continue; // DLC share the root's folder
        final tasks = (info['playTasks'] as List?)?.whereType<Map>().toList() ?? const [];
        final task = tasks.where((t) => t['isPrimary'] == true).firstOrNull ??
            tasks.where((t) => t['type'] == 'FileTask').firstOrNull;
        final path = task?['path'] as String?;
        if (path == null || path.isEmpty) continue;
        final wd = task?['workingDir'] as String?;
        out.add(PcGame(
          store: PcStore.gog,
          id: id,
          title: '${info['name'] ?? p.basename(d)}',
          dir: d,
          exe: p.join(d, path),
          args: _splitArgs(task?['arguments'] as String? ?? ''),
          workingDir: wd == null || wd.isEmpty ? p.dirname(p.join(d, path)) : p.join(d, wd),
        ));
      }
    }
    return out;
  }

  static Future<String?> _regValue(String key, String value) async {
    try {
      final r = await Process.run('reg', ['query', key, '/v', value]);
      if (r.exitCode != 0) return null;
      return RegExp('^\\s+$value\\s+REG_\\w+\\s+(.+?)\\s*\$', multiLine: true, caseSensitive: false)
          .firstMatch('${r.stdout}')
          ?.group(1);
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> _gogRegistryPaths() async {
    try {
      final r = await Process.run('reg', [r'query', r'HKLM\SOFTWARE\WOW6432Node\GOG.com\Games', '/s', '/v', 'path']);
      if (r.exitCode != 0) return const [];
      return [
        for (final m in RegExp(r'^\s+path\s+REG_SZ\s+(.+?)\s*$', multiLine: true).allMatches('${r.stdout}')) m.group(1)!,
      ];
    } catch (_) {
      return const [];
    }
  }

  // -------------------------------------------------------------------- epic

  Future<List<PcGame>> _epic(String manifests) async {
    final out = <PcGame>[];
    final dir = Directory(manifests);
    if (!await dir.exists()) return out;
    await for (final f in dir.list()) {
      if (f is! File || !f.path.toLowerCase().endsWith('.item')) continue;
      Map<String, dynamic> m;
      try {
        m = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      if (m['bIsIncompleteInstall'] == true) continue;
      final app = m['AppName'] as String? ?? '';
      final main = m['MainGameAppName'] as String? ?? app;
      if (app.isEmpty || main != app) continue; // DLC
      final cats = (m['AppCategories'] as List?)?.map((e) => '$e').toList() ?? const <String>[];
      if (cats.isNotEmpty && !cats.contains('games')) continue; // engines, tools
      final ns = m['CatalogNamespace'] as String? ?? '';
      final item = m['CatalogItemId'] as String? ?? '';
      out.add(PcGame(
        store: PcStore.epic,
        id: app,
        title: m['DisplayName'] as String? ?? app,
        dir: m['InstallLocation'] as String? ?? '',
        url: 'com.epicgames.launcher://apps/$ns%3A$item%3A$app?action=launch&silent=true',
      ));
    }
    return out;
  }

  // ------------------------------------------------------------------ launch

  Future<void> launch(PcGame g) async {
    final url = g.url;
    if (url != null) {
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) throw StateError('${g.store.label} did not open. Is it installed?');
      return;
    }
    final exe = g.exe!;
    if (!await File(exe).exists()) throw StateError('Not found: $exe');
    try {
      await Process.start(exe, g.args, workingDirectory: g.workingDir, mode: ProcessStartMode.detached);
    } on ProcessException {
      // Games that need administrator rights can't be started directly; Start-Process shows the UAC prompt.
      String q(String s) => "'${s.replaceAll("'", "''")}'";
      final args = g.args.isEmpty ? '' : ' -ArgumentList ${g.args.map(q).join(',')}';
      await Process.run('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Start-Process -FilePath ${q(exe)} -WorkingDirectory ${q(g.workingDir ?? p.dirname(exe))}$args',
      ]);
    }
  }

  static List<String> _splitArgs(String s) => [
        for (final m in RegExp(r'"([^"]*)"|(\S+)').allMatches(s)) m.group(1) ?? m.group(2)!,
      ];

  // --------------------------------------------------------------------- art

  /// Cover art for [g]: Steam's local cache, else the store's public art
  /// (Steam's CDN, or GOG's game database for GOG and Epic). Looked up once and remembered.
  Future<String?> art(PcGame g) {
    if (g.localArt != null) return SynchronousFuture(g.localArt);
    if (_art.isEmpty) _art.addAll(settings.pcArt);
    final known = _art[g.key];
    if (known != null) return SynchronousFuture(known.isEmpty ? null : known);
    return _artPending.putIfAbsent(g.key, () async {
      String? url;
      try {
        url = g.store == PcStore.steam
            ? 'https://cdn.cloudflare.steamstatic.com/steam/apps/${g.id}/library_600x900.jpg'
            : await _gamesDbCover(g.store == PcStore.gog ? 'gog' : 'epic', g.id);
      } catch (_) {}
      _art[g.key] = url ?? '';
      await settings.setPcArt(_art);
      return url;
    });
  }

  Future<String?> _gamesDbCover(String platform, String id) async {
    final res = await http
        .get(Uri.parse('https://gamesdb.gog.com/platforms/$platform/external_releases/${Uri.encodeComponent(id)}'))
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final game = (jsonDecode(res.body) as Map<String, dynamic>)['game'] as Map<String, dynamic>?;
    final cover = (game?['vertical_cover'] ?? game?['cover']) as Map<String, dynamic>?;
    final fmt = cover?['url_format'] as String?;
    if (fmt == null) return null;
    return fmt.replaceAll('{formatter}', '').replaceAll('{ext}', 'jpg');
  }

  /// The game most recently played, for the hero on the PC page.
  PcGame? get lastPlayed {
    final played = games.where((g) => g.lastPlayed != null).toList()
      ..sort((a, b) => b.lastPlayed!.compareTo(a.lastPlayed!));
    return played.firstOrNull;
  }
}
