// Lenient parsing: RomM's schema shifts between releases (3.x to 5.x), so
// every field is optional. Ported from romm_to_esde_downloader's Models.kt.

Map<String, dynamic>? _obj(Object? v) => v is Map ? v.cast<String, dynamic>() : null;
List<Map<String, dynamic>> _objs(Object? v) =>
    v is List ? v.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList() : const [];

String? _str(Map<String, dynamic>? o, String k) {
  final v = o?[k];
  if (v == null) return null;
  return v is String ? v : v.toString();
}

int? _int(Map<String, dynamic>? o, String k) {
  final v = o?[k];
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt();
  return null;
}

double? _double(Map<String, dynamic>? o, String k) {
  final v = o?[k];
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

bool? _bool(Map<String, dynamic>? o, String k) => o?[k] is bool ? o![k] as bool : null;

List<String> _strList(Map<String, dynamic>? o, String k) {
  final v = o?[k];
  return v is List ? v.where((e) => e != null).map((e) => e.toString()).toList() : const [];
}

String? _nonBlank(String? s) => (s == null || s.trim().isEmpty) ? null : s;

/// A game's title from a file or folder name, as a person would write it:
/// "Legend of Zelda, The - A Link to the Past (USA) [!].sfc" becomes
/// "The Legend of Zelda - A Link to the Past". [extension] (without the dot)
/// is stripped when the name ends with it.
String cleanGameTitle(String raw, {String extension = ''}) {
  var t = raw.trim();
  if (extension.isNotEmpty && t.toLowerCase().endsWith('.${extension.toLowerCase()}')) {
    t = t.substring(0, t.length - extension.length - 1);
  }
  t = t
      .replaceAll(RegExp(r'\s*[(\[][^)\]]*[)\]]'), '') // (USA) (Rev 1) [!] [T+Eng]
      .replaceAll('_', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .replaceAll(RegExp(r'[\s.,-]+$'), '');
  final article = RegExp(r'^(.+?), (The|A|An)\b(.*)$', caseSensitive: false).firstMatch(t);
  if (article != null) t = '${article.group(2)} ${article.group(1)}${article.group(3)}';
  return t.isEmpty ? raw.trim() : t;
}

enum PlayStatus {
  incomplete('incomplete', 'Playing / Incomplete'),
  finished('finished', 'Finished'),
  completed100('completed_100', '100% Completed'),
  retired('retired', 'Retired'),
  neverPlaying('never_playing', 'Never playing');

  const PlayStatus(this.api, this.label);
  final String api;
  final String label;

  static PlayStatus? from(String? v) => values.where((s) => s.api == v).firstOrNull;
}

class RaGameProgress {
  RaGameProgress({
    required this.romRaId,
    required this.maxPossible,
    required this.numAwarded,
    required this.numAwardedHardcore,
    required this.earned,
    required this.hardcore,
  });

  final int? romRaId;
  final int maxPossible;
  final int numAwarded;
  final int numAwardedHardcore;

  /// Badge id -> date earned.
  final Map<String, String> earned;
  final Set<String> hardcore;
}

class RommUser {
  RommUser({
    required this.id,
    required this.username,
    required this.role,
    required this.avatarPath,
    required this.raUsername,
    required this.raProgress,
  });

  factory RommUser.parse(Map<String, dynamic> o) {
    final progress = _objs(_obj(o['ra_progression'])?['results']).map((r) {
      final earnedList = _objs(r['earned_achievements']);
      return RaGameProgress(
        romRaId: _int(r, 'rom_ra_id'),
        maxPossible: _int(r, 'max_possible') ?? 0,
        numAwarded: _int(r, 'num_awarded') ?? 0,
        numAwardedHardcore: _int(r, 'num_awarded_hardcore') ?? 0,
        earned: {
          for (final e in earnedList)
            if (_str(e, 'id') != null) _str(e, 'id')!: _str(e, 'date') ?? '',
        },
        hardcore: {
          for (final e in earnedList)
            if (_str(e, 'date_hardcore') != null && _str(e, 'id') != null) _str(e, 'id')!,
        },
      );
    }).toList();
    return RommUser(
      id: _int(o, 'id') ?? 0,
      username: _str(o, 'username') ?? '',
      role: _str(o, 'role') ?? '',
      avatarPath: _nonBlank(_str(o, 'avatar_path')),
      raUsername: _nonBlank(_str(o, 'ra_username')),
      raProgress: progress,
    );
  }

  final int id;
  final String username;
  final String role;
  final String? avatarPath;
  final String? raUsername;
  final List<RaGameProgress> raProgress;

  int get totalEarned => raProgress.fold(0, (a, p) => a + p.numAwarded);
  int get masteredGames => raProgress.where((p) => p.maxPossible > 0 && p.numAwarded >= p.maxPossible).length;
}

class RommPlatform {
  RommPlatform({
    required this.id,
    required this.slug,
    required this.fsSlug,
    required this.name,
    required this.romCount,
    this.identified = true,
  });

  static const _sourceIds = [
    'igdb_id', 'moby_id', 'ss_id', 'ra_id', 'launchbox_id', 'hasheous_id', 'tgdb_id', 'flashpoint_id',
  ];

  factory RommPlatform.parse(Map<String, dynamic> o) {
    // RomM's own flag when it sends one, else "linked to any metadata source".
    // Servers that send neither count as identified.
    final un = _bool(o, 'is_unidentified');
    final id = _bool(o, 'is_identified');
    final present = _sourceIds.where(o.containsKey).toList();
    final identified = un != null
        ? !un
        : id ?? (present.isEmpty || present.any((k) => o[k] != null));
    return RommPlatform(
      id: _int(o, 'id') ?? 0,
      slug: _str(o, 'slug') ?? '',
      fsSlug: _str(o, 'fs_slug') ?? '',
      name: _str(o, 'display_name') ?? _str(o, 'custom_name') ?? _str(o, 'name') ?? '',
      romCount: _int(o, 'rom_count') ?? 0,
      identified: identified,
    );
  }

  final int id;
  final String slug;
  final String fsSlug;
  final String name;
  final int romCount;

  /// RomM knows which platform this is (matched to IGDB or another source).
  /// A folder it doesn't recognise, like "SEGA Genesis", isn't, and none of
  /// its games can be identified either.
  final bool identified;
}

/// The signed-in user's tracking data for a ROM.
class RomUserProps {
  const RomUserProps({
    this.backlogged = false,
    this.nowPlaying = false,
    this.hidden = false,
    this.rating = 0,
    this.difficulty = 0,
    this.completion = 0,
    this.status,
    this.lastPlayed,
  });

  factory RomUserProps.parse(Map<String, dynamic>? o) => o == null
      ? const RomUserProps()
      : RomUserProps(
          backlogged: _bool(o, 'backlogged') ?? false,
          nowPlaying: _bool(o, 'now_playing') ?? false,
          hidden: _bool(o, 'hidden') ?? false,
          rating: _int(o, 'rating') ?? 0,
          difficulty: _int(o, 'difficulty') ?? 0,
          completion: _int(o, 'completion') ?? 0,
          status: PlayStatus.from(_str(o, 'status')),
          lastPlayed: _str(o, 'last_played'),
        );

  final bool backlogged;
  final bool nowPlaying;
  final bool hidden;
  final int rating;
  final int difficulty;
  final int completion;
  final PlayStatus? status;
  final String? lastPlayed;

  RomUserProps copyWith({
    bool? backlogged,
    bool? nowPlaying,
    int? rating,
    int? difficulty,
    int? completion,
    PlayStatus? Function()? status,
  }) =>
      RomUserProps(
        backlogged: backlogged ?? this.backlogged,
        nowPlaying: nowPlaying ?? this.nowPlaying,
        hidden: hidden,
        rating: rating ?? this.rating,
        difficulty: difficulty ?? this.difficulty,
        completion: completion ?? this.completion,
        status: status != null ? status() : this.status,
        lastPlayed: lastPlayed,
      );
}

class Achievement {
  Achievement({
    required this.badgeId,
    required this.title,
    required this.description,
    required this.points,
    required this.badgeUrl,
    required this.badgeLockedUrl,
    required this.type,
    required this.order,
  });

  final String badgeId;
  final String title;
  final String description;
  final int points;
  final String? badgeUrl;
  final String? badgeLockedUrl;
  final String? type;
  final int order;
}

/// One file of a ROM. [relPath] is its path inside the ROM's folder for
/// multi-file ROMs, else just its name.
class RomFile {
  RomFile(this.id, this.name, this.size, this.relPath);
  final int id;
  final String name;
  final int size;
  final String relPath;
}

/// A game IGDB links to this one: a remake, port, DLC or similar game.
class RelatedGame {
  RelatedGame(this.name, this.coverUrl);
  final String name;
  final String? coverUrl;
}

/// A note on a ROM, the user's own or one another user made public.
class RomNote {
  RomNote(this.author, this.text, {this.title});
  final String author;
  final String? title;
  final String text;
}

/// Everything beyond the basics that RomM's metadata sources give for a
/// game. Only the detail endpoint (/api/roms/{id}) fills most of it.
class RomExtras {
  const RomExtras({
    this.youtubeId,
    this.manual,
    this.players,
    this.gameModes = const [],
    this.perspectives = const [],
    this.themes = const [],
    this.companies = const [],
    this.franchises = const [],
    this.collections = const [],
    this.ageRatings = const [],
    this.altNames = const [],
    this.related = const {},
    this.hltb = const [],
    this.notes = const [],
  });

  static const empty = RomExtras();

  final String? youtubeId;

  /// The manual (PDF) path or URL, when a metadata source supplied one.
  final String? manual;
  final String? players;
  final List<String> gameModes;
  final List<String> perspectives;
  final List<String> themes;
  final List<String> companies;
  final List<String> franchises;
  final List<String> collections;
  final List<String> ageRatings;
  final List<String> altNames;

  /// Heading ('Remakes', 'Similar games' …) → games.
  final Map<String, List<RelatedGame>> related;

  /// HowLongToBeat: (label, hours).
  final List<(String, double)> hltb;
  final List<RomNote> notes;

  /// Names out of a list of strings or of {name: …} objects.
  static List<String> _names(Object? v) {
    if (v is! List) return const [];
    final out = <String>[];
    for (final e in v) {
      final n = e is Map ? (e['name'] ?? e['company']?['name'] ?? e['rating'] ?? e['title']) : e;
      final str = n?.toString().trim() ?? '';
      if (str.isNotEmpty && !out.contains(str)) out.add(str);
    }
    return out;
  }

  static List<String> _pick(Map<String, dynamic>? a, Map<String, dynamic>? b, String k) {
    final x = _names(a?[k]);
    return x.isNotEmpty ? x : _names(b?[k]);
  }

  static String? _cover(Object? v) {
    if (v is! String || v.isEmpty) return null;
    var u = v.startsWith('//') ? 'https:$v' : v;
    u = u.replaceAll(RegExp(r't_(thumb|micro|cover_small)'), 't_cover_big');
    return u;
  }

  static const _relatedKeys = [
    ('remakes', 'Remakes'), ('remasters', 'Remasters'), ('ports', 'Ports'),
    ('expanded_games', 'Expanded editions'), ('expansions', 'Expansions'), ('dlcs', 'DLC'),
    ('similar_games', 'Similar games'),
  ];

  static double? _hours(Object? v) {
    final n = v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
    if (n == null || n <= 0) return null;
    // HowLongToBeat answers in seconds; RomM passes that through, older builds stored hours.
    return n > 500 ? n / 3600 : n;
  }

  factory RomExtras.parse(Map<String, dynamic> o) {
    final meta = _obj(o['metadatum']);
    final igdb = _obj(o['igdb_metadata']);
    final moby = _obj(o['moby_metadata']);
    final ss = _obj(o['ss_metadata']);
    final lb = _obj(o['launchbox_metadata']);
    final hl = _obj(o['hltb_metadata']);

    final related = <String, List<RelatedGame>>{};
    for (final (k, label) in _relatedKeys) {
      final games = _objs(igdb?[k])
          .map((g) => RelatedGame(_str(g, 'name') ?? '', _cover(g['cover_url'])))
          .where((g) => g.name.isNotEmpty)
          .toList();
      if (games.isNotEmpty) related[label] = games;
    }

    final hltb = <(String, double)>[];
    for (final (keys, label) in [
      (['main_story', 'main', 'comp_main'], 'Main story'),
      (['main_plus_extra', 'main_extra', 'comp_plus'], 'Main + extras'),
      (['completionist', 'comp_100'], 'Completionist'),
    ]) {
      for (final k in keys) {
        final h = _hours(hl?[k]);
        if (h != null) {
          hltb.add((label, h));
          break;
        }
      }
    }

    final notes = <RomNote>[];
    for (final n in [..._objs(o['user_notes']), ..._objs(o['all_user_notes']), ..._objs(o['notes'])]) {
      final text = _nonBlank(_str(n, 'note_raw_markdown') ?? _str(n, 'content') ?? _str(n, 'raw_markdown'));
      if (text == null) continue;
      final author = _str(n, 'user__username') ?? _str(n, 'username') ?? _str(_obj(n['user']), 'username') ?? '';
      if (notes.any((x) => x.text == text && x.author == author)) continue;
      notes.add(RomNote(author, text, title: _nonBlank(_str(n, 'title'))));
    }
    final own = _nonBlank(_str(_obj(o['rom_user']), 'note_raw_markdown'));
    if (own != null && !notes.any((x) => x.text == own)) notes.insert(0, RomNote('', own));

    final players = _nonBlank(_str(meta, 'player_count')) ??
        _nonBlank(_str(ss, 'player_count')) ??
        _nonBlank(_str(lb, 'max_players'));

    return RomExtras(
      youtubeId: _nonBlank(_str(igdb, 'youtube_video_id')) ?? _nonBlank(_str(lb, 'youtube_video_id')),
      manual: _nonBlank(_str(o, 'path_manual')) ?? _nonBlank(_str(o, 'url_manual')),
      players: players,
      gameModes: _pick(meta, igdb, 'game_modes'),
      perspectives: _names(igdb?['player_perspectives']),
      themes: _names(igdb?['themes']),
      companies: _pick(meta, igdb, 'companies').isNotEmpty ? _pick(meta, igdb, 'companies') : _names(moby?['companies']),
      franchises: _pick(meta, igdb, 'franchises'),
      collections: _pick(meta, igdb, 'collections'),
      ageRatings: _pick(meta, igdb, 'age_ratings'),
      altNames: _names(igdb?['alternative_names']).isNotEmpty
          ? _names(igdb?['alternative_names'])
          : _names(ss?['alternative_names']),
      related: related,
      hltb: hltb,
      notes: notes,
    );
  }

  bool get hasFacts =>
      players != null ||
      gameModes.isNotEmpty ||
      perspectives.isNotEmpty ||
      companies.isNotEmpty ||
      franchises.isNotEmpty ||
      collections.isNotEmpty ||
      ageRatings.isNotEmpty ||
      altNames.isNotEmpty ||
      themes.isNotEmpty;
}

class Rom {
  Rom({
    required this.id,
    required this.name,
    required this.fsName,
    required this.fsNameNoExt,
    required this.fsExtension,
    required this.platformId,
    required this.platformSlug,
    required this.platformName,
    required this.sizeBytes,
    required this.coverPath,
    required this.coverUrl,
    required this.multiFile,
    required this.user,
    this.identified = true,
    this.summary,
    this.genres = const [],
    this.regions = const [],
    this.developers = const [],
    this.releaseYear,
    this.releaseEpoch,
    this.score,
    this.raId,
    this.achievements = const [],
    this.files = const [],
    this.screenshots = const [],
    this.siblingIds = const [],
    this.extras = RomExtras.empty,
  });

  static const _metadataIds = [
    'igdb_id', 'moby_id', 'ss_id', 'ra_id', 'launchbox_id', 'hasheous_id', 'tgdb_id',
    'flashpoint_id', 'hltb_id', 'gamelist_id', 'sgdb_id',
  ];

  /// RomM's own flag when present, else "matched to at least one metadata source".
  static bool _identified(Map<String, dynamic> o) {
    final un = _bool(o, 'is_unidentified');
    if (un != null) return !un;
    final id = _bool(o, 'is_identified');
    if (id != null) return id;
    final present = _metadataIds.where(o.containsKey).toList();
    if (present.isEmpty) return true; // server too old to tell; never hide
    return present.any((k) => o[k] != null);
  }

  factory Rom.parse(Map<String, dynamic> o) {
    final meta = _obj(o['metadatum']);
    final igdb = _obj(o['igdb_metadata']);
    final ra = _obj(o['merged_ra_metadata']);
    final release = _int(meta, 'first_release_date') ?? _int(igdb, 'first_release_date');
    // first_release_date is epoch millis in newer releases and seconds in older ones.
    final releaseSec = release == null ? null : (release > 100000000000 ? release ~/ 1000 : release);
    final rawScore = _double(meta, 'average_rating') ?? _double(igdb, 'total_rating');
    final fsName = _str(o, 'fs_name') ?? '';
    final fsNoExt = _str(o, 'fs_name_no_ext') ??
        (fsName.contains('.') ? fsName.substring(0, fsName.lastIndexOf('.')) : fsName);
    final fsExt =
        _str(o, 'fs_extension') ?? (fsName.contains('.') ? fsName.substring(fsName.lastIndexOf('.') + 1) : '');
    final identified = _identified(o);
    // RomM names a game it couldn't identify after its file or folder; show
    // a title instead ("Super Mario World (USA).sfc" -> "Super Mario World").
    final given = _nonBlank(_str(o, 'name'));
    final fileish = {fsName, fsNoExt, _str(o, 'fs_name_no_tags')}.whereType<String>().map((x) => x.toLowerCase());
    final name = given != null && !fileish.contains(given.toLowerCase()) && (identified || !RegExp(r'[(\[_]').hasMatch(given))
        ? given
        : cleanGameTitle(given ?? _str(o, 'fs_name_no_tags') ?? fsName, extension: fsExt);
    final romDir = [_str(o, 'fs_path'), fsName].whereType<String>().join('/').replaceAll(RegExp(r'^/+|/+$'), '');

    final files = _objs(o['files'] ?? o['included_files']).map((f) {
      final fname = _str(f, 'file_name') ?? '';
      final full = (_str(f, 'full_path') ?? [_str(f, 'file_path'), fname].whereType<String>().join('/'))
          .replaceAll(RegExp(r'^/+|/+$'), '');
      final rel = romDir.isNotEmpty && full.startsWith('$romDir/') ? full.substring(romDir.length + 1) : fname;
      return RomFile(_int(f, 'id') ?? 0, fname, _int(f, 'file_size_bytes') ?? 0, rel.isEmpty ? fname : rel);
    }).toList();

    final achievements = <Achievement>[];
    final raw = _objs(ra?['achievements']);
    for (var i = 0; i < raw.length; i++) {
      final a = raw[i];
      achievements.add(Achievement(
        badgeId: _str(a, 'badge_id') ?? _str(a, 'ra_id') ?? '$i',
        title: _str(a, 'title') ?? '',
        description: _str(a, 'description') ?? '',
        points: _int(a, 'points') ?? 0,
        badgeUrl: _str(a, 'badge_path') ?? _str(a, 'badge_url'),
        badgeLockedUrl: _str(a, 'badge_path_lock') ?? _str(a, 'badge_url_lock'),
        type: _str(a, 'type'),
        order: _int(a, 'display_order') ?? i,
      ));
    }
    achievements.sort((a, b) => a.order.compareTo(b.order));

    final developers = _strList(meta, 'developers');
    final score = rawScore == null ? null : (rawScore <= 10 ? rawScore * 10 : rawScore).toInt();

    return Rom(
      id: _int(o, 'id') ?? 0,
      name: name,
      fsName: fsName,
      fsNameNoExt: fsNoExt,
      fsExtension: fsExt,
      platformId: _int(o, 'platform_id') ?? 0,
      platformSlug: _str(o, 'platform_slug') ?? '',
      platformName: _str(o, 'platform_display_name') ?? _str(o, 'platform_name') ?? '',
      sizeBytes: _int(o, 'fs_size_bytes') ?? _int(o, 'file_size_bytes') ?? 0,
      coverPath: _str(o, 'path_cover_large') ?? _str(o, 'path_cover_small'),
      coverUrl: _str(o, 'url_cover'),
      multiFile: _bool(o, 'has_multiple_files') ?? _bool(o, 'multi') ?? false,
      user: RomUserProps.parse(_obj(o['rom_user'])),
      identified: identified,
      summary: _str(o, 'summary'),
      genres: _strList(meta, 'genres'),
      regions: _strList(o, 'regions'),
      developers: developers.isNotEmpty ? developers : _strList(meta, 'companies'),
      releaseYear: releaseSec == null ? null : DateTime.fromMillisecondsSinceEpoch(releaseSec * 1000, isUtc: true).year,
      releaseEpoch: releaseSec,
      score: (score != null && score > 0) ? score : null,
      raId: _int(o, 'ra_id'),
      achievements: achievements,
      files: files,
      screenshots: _strList(o, 'merged_screenshots'),
      siblingIds: _objs(o['sibling_roms']).map((s) => _int(s, 'id')).whereType<int>().toList(),
      extras: RomExtras.parse(o),
    );
  }

  final int id;
  final String name;
  final String fsName;
  final String fsNameNoExt;
  final String fsExtension;
  final int platformId;
  final String platformSlug;
  final String platformName;
  final int sizeBytes;
  final String? coverPath;
  final String? coverUrl;
  final bool multiFile;
  final RomUserProps user;
  final bool identified;
  final String? summary;
  final List<String> genres;
  final List<String> regions;
  final List<String> developers;
  final int? releaseYear;

  /// Release date as epoch seconds (UTC).
  final int? releaseEpoch;

  /// Critic/user score normalised to 0–100.
  final int? score;
  final int? raId;
  final List<Achievement> achievements;
  final List<RomFile> files;
  final List<String> screenshots;

  /// Other versions RomM itself considers the same game on this platform.
  final List<int> siblingIds;
  final RomExtras extras;

  /// The few fields kept in the download history, so finished downloads
  /// survive an app restart (see RomDownloadQueue).
  Map<String, dynamic> toHistoryJson() => {
        'id': id,
        'name': name,
        'fs_name': fsName,
        'platform_id': platformId,
        if (coverPath != null) 'cover': coverPath,
        if (coverUrl != null) 'cover_url': coverUrl,
        'size': sizeBytes,
      };

  factory Rom.fromHistoryJson(Map<String, dynamic> j) {
    final fsName = _str(j, 'fs_name') ?? '';
    final dot = fsName.lastIndexOf('.');
    return Rom(
      id: _int(j, 'id') ?? 0,
      name: _str(j, 'name') ?? fsName,
      fsName: fsName,
      fsNameNoExt: dot > 0 ? fsName.substring(0, dot) : fsName,
      fsExtension: dot > 0 ? fsName.substring(dot + 1) : '',
      platformId: _int(j, 'platform_id') ?? 0,
      platformSlug: '',
      platformName: '',
      sizeBytes: _int(j, 'size') ?? 0,
      coverPath: _str(j, 'cover'),
      coverUrl: _str(j, 'cover_url'),
      multiFile: false,
      user: const RomUserProps(),
    );
  }

  Rom withUser(RomUserProps u) => Rom(
        id: id,
        name: name,
        fsName: fsName,
        fsNameNoExt: fsNameNoExt,
        fsExtension: fsExtension,
        platformId: platformId,
        platformSlug: platformSlug,
        platformName: platformName,
        sizeBytes: sizeBytes,
        coverPath: coverPath,
        coverUrl: coverUrl,
        multiFile: multiFile,
        user: u,
        identified: identified,
        summary: summary,
        genres: genres,
        regions: regions,
        developers: developers,
        releaseYear: releaseYear,
        releaseEpoch: releaseEpoch,
        score: score,
        raId: raId,
        achievements: achievements,
        files: files,
        screenshots: screenshots,
        siblingIds: siblingIds,
        extras: extras,
      );
}

class RomPage {
  RomPage(this.items, this.total);
  final List<Rom> items;
  final int total;
}

/// Parses /api/roms, which is a plain list on old servers and paginated on new ones.
RomPage parseRomPage(Object? body, int offset) {
  if (body is List) return RomPage(_objs(body).map(Rom.parse).toList(), body.length);
  final o = _obj(body);
  final items = _objs(o?['items']).map(Rom.parse).toList();
  return RomPage(items, _int(o, 'total') ?? offset + items.length);
}

String? heartbeatVersion(Object? body) {
  final o = _obj(body);
  return _str(_obj(o?['SYSTEM']), 'VERSION') ?? _str(o, 'VERSION');
}

String formatBytes(int b) {
  if (b <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return i == 0 ? '$b B' : '${v.toStringAsFixed(1)} ${units[i]}';
}
