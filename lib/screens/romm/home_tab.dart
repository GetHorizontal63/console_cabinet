import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../romm/featured.dart';
import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';
import 'featured_section.dart';

class _HomeData {
  const _HomeData({this.jumpBack = const [], this.recent = const [], this.rows = const []});
  final List<GameGroup> jumpBack;
  final List<GameGroup> recent;
  final List<(Console, List<GameGroup>)> rows;
}

/// Home: featured games, jump back in, recently added, and a row per console.
/// Ported from romm_to_esde_downloader's HomeScreen.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.onProfile, required this.onConnect});
  final VoidCallback onProfile;
  final VoidCallback onConnect;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  _HomeData _data = const _HomeData();
  List<FeaturedGame> _featured = const [];
  bool _loading = true;
  String? _error;
  String? _refreshError;
  String? _loadedFor;
  int _gen = 0;

  String _keyFor() {
    final s = context.romm;
    return '${s.client.hashCode}|${s.platforms.length}|${s.libraryVersion}|${s.store.showUnidentified}|'
        '${s.enabledPlatformIds.join(',')}';
  }

  void _maybeLoad() {
    final key = _keyFor();
    if (key == _loadedFor) return;
    _loadedFor = key;
    final gen = ++_gen;
    // After the frame: loading sets state.
    scheduleMicrotask(() {
      if (mounted && gen == _gen) _load(gen);
    });
  }

  Future<void> _load(int gen) async {
    final s = context.romm;
    final api = s.client;
    if (api == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    if (s.platforms.isEmpty) {
      try {
        await s.refreshSession();
      } catch (e) {
        if (mounted && gen == _gen) {
          setState(() {
            _error = '$e';
            _loading = false;
          });
        }
        return;
      }
    }
    // Featured is loaded separately so it never delays the rest of Home.
    unawaited(FeaturedLoader.load(api, s.enabledPlatformIds).then((f) {
      if (mounted && gen == _gen) setState(() => _featured = f);
    }).catchError((_) {}));

    try {
      Future<List<Rom>> safe(Future<RomPage> f) => f.then((p) => p.items.where(s.shown).toList()).catchError((_) => <Rom>[]);
      final jump = safe(api.roms(limit: 12, orderBy: 'last_played', orderDir: 'desc', extra: {'last_played': true}));
      final recent = safe(api.roms(limit: 24, orderBy: 'id', orderDir: 'desc'));
      final anyGames = s.platforms.any((p) => p.romCount > 0);
      final rowFutures = <Future<(Console, List<GameGroup>)>>[];
      for (final c in s.consoles) {
        final p = s.platformFor(c);
        if (p == null) continue;
        if (p.romCount == 0 && anyGames) continue;
        if (!s.store.console(c.id).enabled) continue;
        rowFutures.add(safe(api.roms(platformId: p.id, limit: 36)).then((r) => (c, groupRoms(r).take(14).toList())));
      }
      final rows = (await Future.wait(rowFutures)).where((r) => r.$2.isNotEmpty).toList();
      final data = _HomeData(
        jumpBack: groupRoms((await jump).where((r) => r.user.lastPlayed != null || r.user.nowPlaying)),
        recent: groupRoms(await recent).take(16).toList(),
        rows: rows,
      );
      if (mounted && gen == _gen) setState(() => _data = data);
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = '$e');
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    final err = await context.romm.refreshLibrary();
    if (mounted) setState(() => _refreshError = err == null ? null : '$err');
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      if (!s.connected) {
        return EmptyState(
          'Connect to your own RomM server to browse your library and download games into ES-DE style folders.',
          icon: Icons.dns_outlined,
          action: 'Connect to RomM',
          onAction: widget.onConnect,
        );
      }
      _maybeLoad();
      final wide = isWide(context);
      final tileWidth = wide ? 132.0 : 120.0;
      final user = s.user;
      final err = _refreshError ?? (s.libraryVersion == 0 ? s.sessionError : null) ?? _error;
      final screenH = MediaQuery.sizeOf(context).height;
      final t = Theme.of(context).textTheme;

      final children = <Widget>[
        if (!wide)
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Xb.green.withValues(alpha: 0.12), Colors.transparent],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
                child: Row(children: [
                  GestureDetector(
                      onTap: widget.onProfile, child: Avatar(user?.username ?? '?', s.avatarUrl())),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(user?.username ?? 'Not connected',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleMedium),
                      Text(achievementsLabel(user?.totalEarned ?? 0),
                          maxLines: 1, style: t.labelMedium?.copyWith(color: Xb.textDim)),
                    ]),
                  ),
                  if (s.refreshing)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(
                          dimension: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Xb.greenBright)),
                    )
                  else
                    IconButton(tooltip: 'Refresh library', icon: const Icon(Icons.refresh), onPressed: _refresh),
                  IconButton(tooltip: 'Search', icon: const Icon(Icons.search), onPressed: () => openSearch(context)),
                ]),
              ),
            ),
          ),
        if (err != null)
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Xb.error.withValues(alpha: 0.15), borderRadius: tileRadius),
            child: Text(err, style: const TextStyle(color: Xb.error)),
          ),
        if (!wide && _featured.isNotEmpty) ...[
          const SectionHeader('Featured'),
          FeaturedPager(_featured, height: 210, onOpen: (f) => openGame(context, f.group)),
        ],
        if (wide && (_featured.isNotEmpty || _data.jumpBack.isNotEmpty || _data.recent.isNotEmpty))
          _dashboard((screenH * 0.5).clamp(150.0, 320.0)),
        if (!wide && _data.jumpBack.isNotEmpty) ...[
          const SectionHeader('Jump back in'),
          SizedBox(
            height: 300 * 0.56,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _data.jumpBack.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => _HeroCard(_data.jumpBack[i], 300),
            ),
          ),
        ],
        if (!wide && _data.recent.isNotEmpty) ...[
          const SectionHeader('Recently added'),
          RomRow(_data.recent, tileWidth: tileWidth),
        ],
        for (final (c, groups) in _data.rows) ...[
          SectionHeader(c.name,
              action: 'See all', onAction: () => openConsole(context, c), leading: ConsoleIcon(c)),
          RomRow(groups, tileWidth: tileWidth, consoleId: c.id),
        ],
        if (_loading && _data.rows.isEmpty) const Loading(height: 240),
        if (!_loading && _data.rows.isEmpty && _data.recent.isEmpty && _error == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No games found for the supported consoles on this server.',
                style: TextStyle(color: Xb.textDim)),
          ),
        const SizedBox(height: 24),
      ];

      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: children),
      );
    });
  }

  /// Console-dashboard row: featured cards lead, then jump-back-in / recent tiles.
  Widget _dashboard(double h) {
    final seen = <String>{};
    final dash = [..._data.jumpBack, ..._data.recent].where((g) => seen.add(g.key)).take(14).toList();
    final items = <Widget>[
      for (final f in _featured)
        FeaturedCard(f, width: h * 1.9, height: h, onTap: () => openGame(context, f.group)),
      for (final g in dash)
        () {
          final first = _featured.isEmpty && g.key == dash.first.key;
          return _DashTile(
            g,
            width: first ? h * 1.78 : h,
            height: h,
            label: first ? (_data.jumpBack.isNotEmpty ? 'Jump back in' : 'Recently added') : null,
          );
        }(),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: h,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => items[i],
        ),
      ),
    );
  }
}

/// A horizontal row of game tiles.
class RomRow extends StatelessWidget {
  const RomRow(this.groups, {super.key, this.tileWidth = 120, this.consoleId});
  final List<GameGroup> groups;
  final double tileWidth;
  final String? consoleId;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: tileWidth * 4 / 3,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: groups.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => GroupTile(
            groups[i],
            consoleId: consoleId,
            width: tileWidth,
            onTap: () => openGame(context, groups[i]),
          ),
        ),
      );
}

/// Large dashboard tile (wide Home): cover filling the tile, title on a gradient.
class _DashTile extends StatelessWidget {
  const _DashTile(this.g, {required this.width, required this.height, this.label});
  final GameGroup g;
  final double width;
  final double height;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = g.primary;
    final console = s.consoleForPlatform(rom.platformId);
    final tag = ownershipTag(s.ownership(g.versions, console?.id));
    final job = activeJob(context.downloads, g.ids);
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: width,
      height: height,
      child: ClipRRect(
        borderRadius: tileRadius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => openGame(context, g),
            child: Stack(fit: StackFit.expand, children: [
              Cover(s.coverFor(rom), '', accentFor(console)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.5, 1],
                    colors: [Colors.transparent, Color(0xEB000000)],
                  ),
                ),
              ),
              if (tag != null) Positioned(left: 8, top: 8, child: tag),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  if (label != null) Text(label!.toUpperCase(), style: t.labelSmall?.copyWith(color: Xb.greenGlow)),
                  Text(rom.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: (label != null ? t.titleLarge : t.titleSmall)?.copyWith(color: Colors.white)),
                  Text(g.subtitle(rom.platformName) ?? '',
                      maxLines: 1, style: t.labelSmall?.copyWith(color: Xb.textDim)),
                  if (job != null) ...[const SizedBox(height: 6), ProgressBar(job.progress)],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard(this.g, this.width);
  final GameGroup g;
  final double width;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = g.primary;
    final console = s.consoleForPlatform(rom.platformId);
    final own = s.ownership(g.versions, console?.id);
    final t = Theme.of(context).textTheme;
    return SizedBox(
      width: width,
      height: width * 0.56,
      child: ClipRRect(
        borderRadius: tileRadius,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => openGame(context, g),
            child: Stack(fit: StackFit.expand, children: [
              Cover(s.coverFor(rom), rom.name, accentFor(console)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xE6000000)],
                  ),
                ),
              ),
              if (!own.here && own.elsewhere.isNotEmpty)
                Positioned(left: 8, top: 8, child: OwnedElsewhereBadge(own.elsewhere)),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(rom.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleMedium?.copyWith(color: Colors.white)),
                  const SizedBox(height: 6),
                  Row(children: [
                    const Icon(Icons.play_arrow, size: 16, color: Xb.greenGlow),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(rom.platformName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.labelMedium?.copyWith(color: Xb.textDim)),
                    ),
                    if (rom.user.completion > 0) ...[
                      const SizedBox(width: 6),
                      Pill('${rom.user.completion}%', color: Xb.green.withValues(alpha: 0.6)),
                    ],
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
