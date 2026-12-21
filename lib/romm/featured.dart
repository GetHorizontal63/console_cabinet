import 'game_keys.dart';
import 'romm_client.dart';
import 'romm_models.dart';

enum FeaturedKind { anniversary, acclaimed }

/// One highlighted game for the Featured carousel. [label] is the short
/// eyebrow ("20 YEARS TODAY"), [detail] the line under the title.
class FeaturedGame {
  FeaturedGame(this.group, this.kind, this.label, this.detail, this.rank);
  final GameGroup group;
  final FeaturedKind kind;
  final String label;
  final String detail;
  final int rank;
}

/// Anniversaries (games released on or near today's date in past years,
/// milestone years first) followed by the highest-rated games. Results are
/// re-checked here so servers that ignore the filters still work.
/// Ported from romm_to_esde_downloader's Featured.kt.
class FeaturedLoader {
  static const _windowDays = 3; // today ± 3 → 7 released_days values (RomM allows 12)
  static const _acclaimedMin = 80; // score out of 100
  static const _maxItems = 10;
  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  static Future<List<FeaturedGame>> load(RommClient api, Set<int> platformIds, {DateTime? now}) async {
    final t = now ?? DateTime.now();
    final today = DateTime.utc(t.year, t.month, t.day);
    final days = [
      for (var i = -_windowDays; i <= _windowDays; i++)
        () {
          final d = today.add(Duration(days: i));
          return '${d.month}-${d.day}';
        }(),
    ];

    final results = await Future.wait([
      api
          .roms(limit: 120, orderBy: '', extra: {'released_days': days, 'released_before_year': today.year})
          .then((pg) => pg.items)
          .catchError((_) => <Rom>[]),
      api
          .roms(limit: 60, orderBy: 'average_rating', orderDir: 'desc')
          .then((pg) => pg.items)
          .catchError((_) => <Rom>[]),
    ]);

    final anniv = <FeaturedGame>[];
    for (final g in groupRoms(results[0].where((r) => platformIds.contains(r.platformId)))) {
      final sec = g.versions.map((v) => v.releaseEpoch).whereType<int>().firstOrNull;
      if (sec == null) continue;
      final released = DateTime.fromMillisecondsSinceEpoch(sec * 1000, isUtc: true);
      final years = today.year - released.year;
      if (years <= 0) continue;
      // Feb 29 has no anniversary in other years.
      if (released.month == 2 && released.day == 29 && !_isLeap(today.year)) continue;
      final thisYear = DateTime.utc(today.year, released.month, released.day);
      final offset = thisYear.difference(today).inDays;
      if (offset.abs() > _windowDays) continue;
      final milestone = years % 5 == 0;
      final label = offset == 0 ? '$years ${years == 1 ? 'YEAR' : 'YEARS'} TODAY' : '${_ordinal(years)} ANNIVERSARY';
      final when = offset == 0
          ? 'Released ${_months[released.month - 1]} ${released.day}, ${released.year}'
          : offset > 0
              ? 'Turns $years in $offset ${offset == 1 ? 'day' : 'days'}'
              : 'Turned $years ${-offset} ${offset == -1 ? 'day' : 'days'} ago';
      // Today first, then milestone years, then closeness to today, then score.
      final rank = (offset == 0 ? 0 : 1000) + (milestone ? 0 : 500) + offset.abs() * 10 - (g.primary.score ?? 0) ~/ 10;
      anniv.add(FeaturedGame(g, FeaturedKind.anniversary, label, when, rank));
    }
    anniv.sort((a, b) => a.rank.compareTo(b.rank));

    final acclaimedGroups = groupRoms(
        results[1].where((r) => platformIds.contains(r.platformId) && (r.score ?? 0) >= _acclaimedMin))
      ..sort((a, b) => (b.primary.score ?? 0).compareTo(a.primary.score ?? 0));
    final acclaimed = acclaimedGroups.map((g) {
      final s = g.primary.score ?? 0;
      return FeaturedGame(g, FeaturedKind.acclaimed, s >= 90 ? 'MUST PLAY' : 'CRITICALLY ACCLAIMED',
          'Rated $s/100${g.primary.releaseYear != null ? ' · ${g.primary.releaseYear}' : ''}', 10000 - s);
    });

    // Anniversaries lead but leave room for acclaimed picks; one entry per title across consoles.
    final seen = <String>{};
    return [...anniv.take(6), ...acclaimed]
        .where((f) => seen.add(GameKeys.groupKey(f.group.primary)))
        .take(_maxItems)
        .toList();
  }

  static bool _isLeap(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

  static String _ordinal(int n) {
    final suffix = (n % 100 >= 11 && n % 100 <= 13)
        ? 'TH'
        : switch (n % 10) {
            1 => 'ST',
            2 => 'ND',
            3 => 'RD',
            _ => 'TH',
          };
    return '$n$suffix';
  }
}
