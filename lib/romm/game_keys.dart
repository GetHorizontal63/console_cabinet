import 'romm_models.dart';

/// Title normalisation shared by version grouping (same game, same console)
/// and cross-console ownership ("you already have this on PS2").
/// Ported from romm_to_esde_downloader's GameGrouping.kt.
///
/// "Test Drive Unlimited (USA) (Rev 1).iso" and "Test Drive: Unlimited [EU]"
/// both become "testdriveunlimited".
class GameKeys {
  static final _tags = RegExp(r'[(\[{][^)\]}]*[)\]}]');
  static final _ext = RegExp(r'\.[A-Za-z0-9]{1,5}$');
  static final _disc = RegExp(r'\b(disc|disk|cd)\s*\d+\b');
  static final _leadingThe = RegExp(r'^the\s+');
  static final _trailingThe = RegExp(r',\s*the\b');
  static final _notAlnum = RegExp(r'[^\p{L}\p{N}]', unicode: true);

  static String key(String raw, {bool stripExtension = false}) {
    var s = raw;
    if (stripExtension) s = s.replaceAll(_ext, '');
    s = s.replaceAll(_tags, ' ').toLowerCase().replaceAll('&', ' and ');
    s = s.replaceAll(_disc, ' ').replaceAll(_trailingThe, ' ').trim().replaceAll(_leadingThe, '');
    return s.replaceAll(_notAlnum, '');
  }

  /// All keys a ROM can be recognised by. Very short keys are ignored to avoid false hits.
  static Set<String> keysFor(Rom rom) => {
        key(rom.name),
        key(rom.fsNameNoExt),
        key(rom.fsName, stripExtension: true),
      }.where((k) => k.length >= 3).toSet();

  /// Key used to group versions on one console: the matched title, falling back to the file name.
  static String groupKey(Rom rom) {
    final k = key(rom.name);
    if (k.isNotEmpty) return k;
    final f = key(rom.fsNameNoExt);
    return f.isNotEmpty ? f : 'id${rom.id}';
  }

  static final _good = RegExp(r'usa|\bus\b|world|\(u\)|\(w\)|en\b');
  static final _ok = RegExp(r'europe|\beu\b|\(e\)|uk\b|australia');
  static final _jp = RegExp(r'japan|\(j\)');
  static final _bad = RegExp(r'beta|proto|demo|sample|kiosk|\[b\]|hack|pirate|unl\b');

  /// Higher = better default pick when a game has several versions.
  static int preference(Rom r) {
    final n = '${r.fsName} ${r.regions.join(' ')}'.toLowerCase();
    var s = _good.hasMatch(n)
        ? 30
        : _ok.hasMatch(n)
            ? 20
            : _jp.hasMatch(n)
                ? 5
                : 10;
    if (_bad.hasMatch(n)) s -= 50;
    return s;
  }

  static int compareVersions(Rom a, Rom b) {
    final p = preference(b).compareTo(preference(a));
    return p != 0 ? p : a.fsName.compareTo(b.fsName);
  }
}

/// One game on one console, possibly with several versions (regions, revisions, dumps).
class GameGroup {
  GameGroup(this.key, this.versions);
  final String key;
  final List<Rom> versions;

  Rom get primary => versions.first;
  List<int> get ids => versions.map((r) => r.id).toList();

  /// "3 versions" when grouped, otherwise [fallback].
  String? subtitle(String? fallback) => versions.length > 1 ? '${versions.length} versions' : fallback;
}

/// Groups ROMs by (platform, normalised title), keeping first-seen order and
/// putting the preferred version first.
List<GameGroup> groupRoms(Iterable<Rom> roms) {
  final map = <String, List<Rom>>{};
  for (final r in roms) {
    map.putIfAbsent('${r.platformId}|${GameKeys.groupKey(r)}', () => []).add(r);
  }
  return map.entries.map((e) {
    final seen = <int>{};
    final v = e.value.where((r) => seen.add(r.id)).toList()..sort(GameKeys.compareVersions);
    return GameGroup(e.key, v);
  }).toList();
}

/// Snapshot of what is on the device, across every console folder.
class DeviceIndex {
  const DeviceIndex({this.byConsole = const {}, this.keyConsoles = const {}, this.files = const {}});

  /// Console id -> entries in that console's folder, names as they are on disk.
  final Map<String, List<DeviceFile>> files;

  /// Console id -> lower-cased entry names in that console's folder.
  final Map<String, Set<String>> byConsole;

  /// Normalised title -> console ids that have it.
  final Map<String, Set<String>> keyConsoles;

  Set<String> namesIn(String? consoleId) => consoleId == null ? const {} : byConsole[consoleId] ?? const {};
}

/// One entry in a console's folder: a game file, or a folder holding one.
class DeviceFile {
  const DeviceFile(this.name, {this.isDir = false});
  final String name;
  final bool isDir;

  String get lower => name.toLowerCase();

  /// Normalised title, for matching against RomM.
  String get key => GameKeys.key(name, stripExtension: !isDir);
}

/// [exact]: this exact ROM file is in this console's folder.
/// [here]: some version of this game is on this console.
/// [elsewhere]: other consoles (ids) that have the same game.
class Ownership {
  const Ownership(this.exact, this.here, this.elsewhere);
  static const none = Ownership(false, false, []);
  final bool exact;
  final bool here;
  final List<String> elsewhere;
}
