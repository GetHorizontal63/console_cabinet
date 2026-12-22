import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../romm/featured.dart';
import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/console_art.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

class _HomeData {
  const _HomeData({this.jumpBack = const [], this.recent = const [], this.rows = const []});
  final List<GameGroup> jumpBack;
  final List<GameGroup> recent;
  final List<(Console, List<GameGroup>)> rows;
}

/// Home: a hero for the featured game, Jump back in as a focus carousel,
/// recently added, and a row per console.
class HomeTab extends StatefulWidget {
  const HomeTab({super.key, required this.onConnect});
  final VoidCallback onConnect;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  _HomeData _data = const _HomeData();
  List<FeaturedGame> _featured = const [];
  int _f = 0;
  Timer? _advance;
  bool _loading = true;
  String? _error;
  String? _refreshError;
  String? _loadedFor;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _advance = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && _featured.length > 1) setState(() => _f = (_f + 1) % _featured.length);
    });
  }

  @override
  void dispose() {
    _advance?.cancel();
    super.dispose();
  }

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
      if (mounted && gen == _gen) {
        setState(() {
          _featured = f;
          _f = 0;
        });
      }
    }).catchError((_) {}));

    try {
      Future<List<Rom>> safe(Future<RomPage> f) =>
          f.then((p) => p.items.where(s.shown).toList()).catchError((_) => <Rom>[]);
      final jump = safe(api.roms(limit: 30, orderBy: 'last_played', orderDir: 'desc', extra: {'last_played': true}));
      final recent = safe(api.roms(limit: 24, orderBy: 'id', orderDir: 'desc'));
      final anyGames = s.platforms.any((p) => p.romCount > 0);
      final rowFutures = <Future<(Console, List<GameGroup>)>>[];
      for (final c in s.consoles) {
        final ids = [for (final x in s.platformsFor(c)) x.id];
        if (ids.isEmpty) continue;
        if (s.romCountFor(c) == 0 && anyGames) continue;
        if (!s.store.console(c.id).enabled) continue;
        rowFutures.add(safe(api.roms(platformIds: ids, limit: 36)).then((r) => (c, groupRoms(r).take(14).toList())));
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

  /// The game in the hero: the current featured pick, else the latest played or added.
  (GameGroup, FeaturedGame?)? get _heroGame {
    if (_featured.isNotEmpty) {
      final f = _featured[_f.clamp(0, _featured.length - 1).toInt()];
      return (f.group, f);
    }
    if (_data.jumpBack.isNotEmpty) return (_data.jumpBack.first, null);
    if (_data.recent.isNotEmpty) return (_data.recent.first, null);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final wide = isWide(context);
      if (!s.connected) {
        return Padding(
          padding: EdgeInsets.only(top: wide ? 80 : MediaQuery.paddingOf(context).top),
          child: EmptyState(
            'Connect to your own RomM server to browse your library and download games into ES-DE style folders.',
            title: 'Connect your library',
            action: 'Connect to RomM',
            onAction: widget.onConnect,
          ),
        );
      }
      _maybeLoad();
      final err = _refreshError ?? (s.libraryVersion == 0 ? s.sessionError : null) ?? _error;
      final carousel = _data.jumpBack.isNotEmpty ? _data.jumpBack : _data.recent;
      final carouselTitle = _data.jumpBack.isNotEmpty ? 'Jump back in' : 'Recently added';
      final bottom = MediaQuery.paddingOf(context).bottom;
      final pad = wide ? 0.0 : 18.0;

      final children = <Widget>[
        wide ? _heroDesktop(context) : _heroMobile(context),
        if (err != null) Padding(padding: EdgeInsets.fromLTRB(wide ? 100 : 18, 24, wide ? 100 : 18, 0), child: _ErrorLine(err)),
        if (carousel.isNotEmpty) ...[
          SizedBox(height: wide ? 60 : 30),
          SectionRule(carouselTitle, size: wide ? 13 : 11.5),
          SizedBox(height: wide ? 40 : 24),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: FocusCarousel<GameGroup>(
              items: carousel,
              mobile: !wide,
              onOpen: (g) => openGame(context, g),
              card: (context, g, centre) => _CarouselCard(g, big: wide),
            ),
          ),
        ],
        if (_data.rows.length > 1) ...[
          SizedBox(height: wide ? 70 : 34),
          SectionRule('Consoles', size: wide ? 13 : 11.5),
          SizedBox(height: wide ? 40 : 24),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: FocusCarousel<(Console, int)>(
              items: [
                // The user's console order (A–Z or launch year), with game counts.
                for (final c in sortConsoles(_data.rows.map((r) => r.$1), context.services.settings.consoleSort))
                  (c, s.romCountFor(c) > 0 ? s.romCountFor(c) : _data.rows.firstWhere((r) => r.$1.id == c.id).$2.length),
              ],
              mobile: !wide,
              onOpen: (e) => openConsole(context, e.$1),
              card: (context, e, centre) => ConsoleWheelCard(e.$1, games: e.$2, big: wide, centre: centre),
            ),
          ),
        ],
        if (_data.jumpBack.isNotEmpty && _data.recent.isNotEmpty)
          _PosterRow(title: 'Recently added', kicker: '${_data.recent.length} games', groups: _data.recent, mobile: !wide),
        for (final (c, groups) in _data.rows)
          _PosterRow(
            title: c.shortName,
            kicker: '${c.maker} · ${s.romCountFor(c) > 0 ? s.romCountFor(c) : groups.length} games',
            groups: groups,
            consoleId: c.id,
            mobile: !wide,
            onSeeAll: () => openConsole(context, c),
          ),
        if (_loading && _data.rows.isEmpty) const Padding(padding: EdgeInsets.only(top: 40), child: Loading(height: 80)),
        if (!_loading && _data.rows.isEmpty && _data.recent.isEmpty && _error == null)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: EmptyState('No games found for the supported consoles on this server.',
                action: 'Refresh library', onAction: _refresh),
          ),
        SizedBox(height: (wide ? 100 : 40) + bottom),
      ];

      return RefreshIndicator(
        onRefresh: _refresh,
        color: Cc.accent,
        backgroundColor: Cc.ink,
        child: ListView(
          padding: EdgeInsets.zero,
          physics: const AlwaysScrollableScrollPhysics(),
          // Lets the hero's art fade out past the desktop column instead of being cut off.
          clipBehavior: Clip.none,
          children: children,
        ),
      );
    });
  }

  // ------------------------------------------------------------------ hero

  /// Full details (screenshots, summary, genres) for hero games; list results
  /// from RomM are trimmed. Fetched once per game, in the background.
  final Map<int, Rom> _details = {};
  final Set<int> _fetching = {};

  Rom _rich(Rom r) {
    final d = _details[r.id];
    if (d != null) return d;
    final api = context.romm.client;
    if (api != null && _fetching.add(r.id)) {
      api.rom(r.id).then((full) {
        if (mounted) setState(() => _details[r.id] = full);
      }).catchError((_) {});
    }
    return r;
  }

  /// Desktop hero, in the spirit of a console's big-screen mode: the game's
  /// screenshot across the whole hero (fading out past the column), its
  /// details and actions on the left, the box art on the right, and page
  /// dashes for the featured picks.
  Widget _heroDesktop(BuildContext context) {
    final s = context.romm;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = (size.height * 0.86).clamp(620.0, 980.0).toDouble();
    final side = DesktopPage.sideOf(context);
    final hero = _heroGame;
    final base = hero?.$1.primary;
    final rom = base == null ? null : _rich(base);
    final f = hero?.$2;
    final cover = rom == null ? null : s.coverFor(rom);
    final shots = rom?.screenshots ?? const <String>[];
    final shot = shots.isEmpty ? null : s.client?.resolveAsset(shots.first);
    final coverW = (w * 0.19).clamp(200.0, 320.0).toDouble();
    final textW = math.min(700.0, w - coverW - side * 3);
    final tags = rom == null
        ? const <String>[]
        : [
            ...rom.genres.take(3),
            if (rom.score != null) 'Rated ${rom.score}',
            ...rom.regions.take(2),
            if (rom.sizeBytes > 0) formatBytes(rom.sizeBytes),
          ];
    final summary = rom?.summary?.trim();
    final backdrop = shot != null
        ? RommImage(shot, fit: BoxFit.cover)
        : cover != null
            ? BlurredArt(cover, sigma: 16, opacity: 0.6)
            : const SizedBox.shrink();
    final dashes = math.min(_featured.length, 10);
    final dashStart = (_f - dashes + 1).clamp(0, math.max(0, _featured.length - dashes)).toInt();

    return SizedBox(
      height: h,
      child: Stack(clipBehavior: Clip.none, children: [
        // The game's screenshot across the hero, running past the column and fading out.
        Positioned.fill(
          child: BleedFade(
            child: ClipRect(
              child: Stack(fit: StackFit.expand, children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 600),
                  child: KeyedSubtree(
                    key: ValueKey(shot ?? cover ?? ''),
                    child: Opacity(opacity: Cc.dark ? 0.85 : 0.6, child: backdrop),
                  ),
                ),
                // Dark where the text sits, and into the page at the bottom.
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Cc.bg.withValues(alpha: 0.94), Cc.bg.withValues(alpha: 0.6), Cc.bg.withValues(alpha: 0.12)],
                      stops: const [0, 0.42, 1],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Cc.bg.withValues(alpha: 0.8), Cc.bg.withValues(alpha: 0), Cc.bg.withValues(alpha: 0), Cc.bg],
                      stops: const [0, 0.2, 0.6, 1],
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        if (rom != null && hero != null)
          Positioned(
            left: side,
            bottom: h * 0.15,
            width: textW,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (f != null) ...[
                Row(children: [
                  const TargetDot(size: 14),
                  const SizedBox(width: 10),
                  TrackedText(f.label.toUpperCase(), style: CcType.label(13, color: Cc.accent)),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(f.detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.body(12, color: Cc.dim)),
                  ),
                ]),
                const SizedBox(height: 18),
              ],
              TrackedText([rom.platformName, if (rom.releaseYear != null) '${rom.releaseYear}'].join(' · ').toUpperCase(),
                  style: CcType.kicker(13, color: Cc.fg)),
              const SizedBox(height: 12),
              TrackedText(rom.name.toUpperCase(),
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: CcType.display(math.min(76.0, w * 0.045))),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 18),
                Wrap(spacing: 8, runSpacing: 8, children: [for (final t in tags) CcTag(t, size: 9.5, muted: true)]),
              ],
              if (summary != null && summary.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(summary, maxLines: 4, overflow: TextOverflow.ellipsis, style: CcType.body(14, color: Cc.body)),
              ],
              const SizedBox(height: 28),
              Row(children: [
                _GetButton(hero.$1, height: 46),
                const SizedBox(width: 12),
                CcButton('View game', () => openGame(context, hero.$1), kind: CcButtonKind.inverse, height: 46),
              ]),
            ]),
          )
        else if (_loading)
          Positioned(left: side, bottom: h * 0.25, width: 200, child: const Loading(height: 40)),
        if (cover != null && rom != null)
          Positioned(
            right: side,
            bottom: h * 0.15,
            width: coverW,
            height: coverW * 4 / 3,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: DecoratedBox(
                key: ValueKey(cover),
                decoration: BoxDecoration(border: Border.all(color: Cc.line), boxShadow: Cc.glow(0.35, 40)),
                child: ClipRect(child: CoverArt(cover, title: rom.name)),
              ),
            ),
          ),
        Positioned(
          left: side,
          right: side,
          bottom: h * 0.05,
          child: Row(children: [
            const CodeLabel('CC-HOME 01 ▾'),
            const Spacer(),
            for (var i = dashStart; i < dashStart + dashes; i++)
              Semantics(
                button: true,
                label: 'Featured ${i + 1}',
                child: InkWell(
                  onTap: () => setState(() => _f = i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: i == _f ? 40 : 22,
                      height: 3,
                      color: i == _f ? Cc.accent : Cc.fgA(0.3),
                    ),
                  ),
                ),
              ),
            const SizedBox(width: 18),
            CcIconBox(Icons.refresh, _refresh, tooltip: 'Refresh library', busy: s.refreshing),
          ]),
        ),
      ]),
    );
  }

  Widget _heroMobile(BuildContext context) {
    final s = context.romm;
    final w = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    final h = 580.0 + top;
    final hero = _heroGame;
    final rom = hero?.$1.primary;
    final cover = rom == null ? null : s.coverFor(rom);
    final colW = w * 0.59;

    return SizedBox(
      height: h,
      child: Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(child: BlurredArt(cover, sigma: 22, opacity: Cc.dark ? 0.3 : 0.2, grey: true)),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.4),
                colors: [Cc.glowTop.withValues(alpha: 0.3), Cc.bg.withValues(alpha: 0.7), Cc.bg],
                stops: const [0, 0.6, 1],
              ),
            ),
          ),
        ),
        Positioned(
          left: (w - colW) / 2,
          top: 0,
          width: colW,
          height: h,
          child: Stack(fit: StackFit.expand, children: [
            const PortraitColumn(borders: true),
            if (cover != null)
              FadeDown(
                from: 0.3,
                child: Padding(
                  padding: EdgeInsets.only(top: top + 64, bottom: h * 0.32),
                  child: CoverArt(cover, alignment: Alignment.topCenter),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Cc.bg.withValues(alpha: 0), Cc.bg],
                  stops: const [0.5, 0.95],
                ),
              ),
            ),
          ]),
        ),
        Positioned(left: 0, right: 0, top: top + 64, height: 1, child: ColoredBox(color: Cc.lineFaint)),
        // Top bar.
        Positioned(
          left: 18,
          right: 12,
          top: top,
          height: 64,
          child: Row(children: [
            const CcLogo(compact: true),
            const Spacer(),
            CcIconBox(Icons.refresh, _refresh, tooltip: 'Refresh library', size: 44, busy: s.refreshing),
            const SizedBox(width: 10),
            CcIconBox(Icons.search, () => openSearch(context), tooltip: 'Search all games', size: 44),
          ]),
        ),
        if (hero?.$2 != null)
          Positioned(
            left: 18,
            top: top + 94,
            child: _FeaturedPager(_featured, _f, (i) => setState(() => _f = i), compact: true),
          ),
        if (hero != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Column(children: [
              TrackedText([rom!.platformName, if (rom.releaseYear != null) '${rom.releaseYear}'].join(' · ').toUpperCase(),
                  textAlign: TextAlign.center, style: CcType.kicker(10, color: Cc.fg)),
              const SizedBox(height: 8),
              TrackedText(rom.name.toUpperCase(),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: CcType.display(rom.name.length > 28 ? 24 : 30)),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: CcButton('View game', () => openGame(context, hero.$1),
                      kind: CcButtonKind.inverse, height: 44, fontSize: 10, expand: true),
                ),
                const SizedBox(width: 10),
                Expanded(child: _GetButton(hero.$1, height: 44, expand: true)),
              ]),
            ]),
          )
        else if (_loading)
          const Positioned(left: 0, right: 0, bottom: 60, child: Loading(height: 40)),
      ]),
    );
  }
}

/// Dots, an accent rule and the featured pick's label: the concept's pager.
class _FeaturedPager extends StatelessWidget {
  const _FeaturedPager(this.items, this.index, this.onPick, {this.compact = false});
  final List<FeaturedGame> items;
  final int index;
  final ValueChanged<int> onPick;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final f = items[index.clamp(0, items.length - 1).toInt()];
    final shown = math.min(items.length, 6);
    // Keep the current dot in view when there are more picks than dots.
    final int start = (index - shown + 1).clamp(0, math.max(0, items.length - shown)).toInt();
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Column(children: [
          for (var i = start; i < start + shown; i++)
            Semantics(
              button: true,
              label: 'Featured ${i + 1}',
              child: InkWell(
                onTap: () => onPick(i),
                child: SizedBox.square(
                  dimension: compact ? 18 : 26,
                  child: Center(
                    child: i == index
                        ? TargetDot(size: compact ? 12 : 14)
                        : Container(
                            width: compact ? 6 : 8,
                            height: compact ? 6 : 8,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: Cc.faint),
                          ),
                  ),
                ),
              ),
            ),
        ]),
      ),
      SizedBox(width: compact ? 12 : 16),
      Container(width: 2, height: compact ? 56 : 78, color: Cc.accent),
      SizedBox(width: compact ? 12 : 16),
      SizedBox(
        width: compact ? 160 : 240,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TrackedText(f.label.toUpperCase(), style: CcType.display(compact ? 17 : 26)),
          SizedBox(height: compact ? 4 : 8),
          Text(f.detail, style: CcType.body(compact ? 10.5 : 12)),
        ]),
      ),
    ]);
  }
}

/// The main action for a game: Download, its progress, or On device.
class _GetButton extends StatelessWidget {
  const _GetButton(this.g, {this.height = 42, this.expand = false});
  final GameGroup g;
  final double height;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = g.primary;
    final console = s.consoleForPlatform(rom.platformId);
    final fs = height >= 44 ? 10.0 : 10.5;
    if (console == null) return const SizedBox.shrink();
    final job = activeJob(context.downloads, g.ids);
    if (job != null) {
      final p = job.progress;
      return CcButton(p == null ? job.phase : '${job.phase} ${(p * 100).round()}%', null,
          height: height, fontSize: fs, expand: expand);
    }
    if (s.ownership(g.versions, console.id).here) {
      return CcButton('Play', () => playGroup(context, g, console.id),
          kind: CcButtonKind.accent, icon: Icons.play_arrow, height: height, fontSize: fs, expand: expand);
    }
    return CcButton('Download', () => downloadRom(context, rom, console.id),
        kind: CcButtonKind.accent, height: height, fontSize: fs, expand: expand);
  }
}

/// Art and labels inside a carousel card.
class _CarouselCard extends StatelessWidget {
  const _CarouselCard(this.g, {required this.big});
  final GameGroup g;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = g.primary;
    final console = s.consoleForPlatform(rom.platformId);
    final job = activeJob(context.downloads, g.ids);
    final kicker = [
      console?.shortName ?? rom.platformName,
      if (rom.user.completion > 0) '${rom.user.completion}%',
    ].join(' · ');
    return Stack(fit: StackFit.expand, children: [
      CoverArt(s.coverFor(rom), title: rom.name),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.45, 1],
            colors: [Color(0x00000000), Color(0xEB000000)],
          ),
        ),
      ),
      Positioned(
        left: 12,
        right: 12,
        bottom: big ? 20 : 16,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TrackedText(kicker.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CcType.kicker(big ? 9 : 8, color: Colors.white)),
          const SizedBox(height: 6),
          TrackedText(rom.name.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CcType.display(big ? 17 : 15, color: Colors.white)),
          if (job != null) ...[
            const SizedBox(height: 8),
            TrackLine(job.progress, height: 6, base: const Color(0x40FFFFFF)),
          ],
        ]),
      ),
    ]);
  }
}

/// A heading with a ring dot and kicker, then a scrolling row of posters.
class _PosterRow extends StatefulWidget {
  const _PosterRow({
    required this.title,
    required this.kicker,
    required this.groups,
    required this.mobile,
    this.consoleId,
    this.onSeeAll,
  });

  final String title;
  final String kicker;
  final List<GameGroup> groups;
  final bool mobile;
  final String? consoleId;
  final VoidCallback? onSeeAll;

  @override
  State<_PosterRow> createState() => _PosterRowState();
}

class _PosterRowState extends State<_PosterRow> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _page(int dir) {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    _scroll.animateTo((p.pixels + dir * p.viewportDimension * 0.8).clamp(0.0, p.maxScrollExtent).toDouble(),
        duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.mobile;
    final w = MediaQuery.sizeOf(context).width;
    final side = m ? 18.0 : (w * 0.07).clamp(40.0, 140.0).toDouble();
    final tileW = m ? 104.0 : 162.0;
    final tileH = tileW * 4 / 3;
    final list = ListView.separated(
      controller: _scroll,
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: m ? side : 0),
      itemCount: widget.groups.length,
      separatorBuilder: (_, _) => SizedBox(width: m ? 10 : 16),
      itemBuilder: (context, i) => SizedBox(
        width: tileW,
        child: GroupPoster(
          widget.groups[i],
          consoleId: widget.consoleId,
          platformKicker: widget.consoleId == null,
          titleSize: m ? 9.5 : 11,
          onTap: () => openGame(context, widget.groups[i]),
        ),
      ),
    );

    final header = Row(children: [
      RingDot(size: m ? 10 : 12),
      SizedBox(width: m ? 10 : 14),
      Flexible(
        child: TrackedText(widget.title.toUpperCase(),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.display(m ? 17 : 22)),
      ),
      SizedBox(width: m ? 10 : 14),
      TrackedText(widget.kicker.toUpperCase(), style: CcType.kicker(m ? 7.5 : 9, color: Cc.dim)),
      if (!m) ...[const SizedBox(width: 14), Expanded(child: Container(height: 1, color: Cc.lineFaint))] else const Spacer(),
      if (widget.onSeeAll != null) ...[
        SizedBox(width: m ? 4 : 14),
        m
            ? TextButton(onPressed: widget.onSeeAll, child: TrackedText('SEE ALL »', style: CcType.label(9.5, color: Cc.fg)))
            : CcButton('See all', widget.onSeeAll,
                trailingIcon: Icons.keyboard_double_arrow_right, height: 32, fontSize: 10),
      ],
    ]);

    if (m) {
      return Padding(
        padding: const EdgeInsets.only(top: 36),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: EdgeInsets.symmetric(horizontal: side), child: header),
          const SizedBox(height: 6),
          SizedBox(height: tileH, child: list),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 70),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: EdgeInsets.symmetric(horizontal: side), child: header),
        const SizedBox(height: 22),
        SizedBox(
          height: tileH,
          child: Row(children: [
            SizedBox(
              width: side,
              child: Center(
                child: IconButton(
                  tooltip: 'Scroll left',
                  onPressed: () => _page(-1),
                  icon: Icon(Icons.keyboard_double_arrow_left, color: Cc.fg),
                ),
              ),
            ),
            Expanded(child: list),
            SizedBox(
              width: side,
              child: Center(
                child: IconButton(
                  tooltip: 'Scroll right',
                  onPressed: () => _page(1),
                  icon: Icon(Icons.keyboard_double_arrow_right, color: Cc.fg),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// An error under an accent-red rule.
class _ErrorLine extends StatelessWidget {
  const _ErrorLine(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
          color: Cc.panel,
          border: Border(left: BorderSide(color: Cc.error, width: 2)),
        ),
        child: Text(text, style: CcType.body(12, color: Cc.error)),
      );
}
