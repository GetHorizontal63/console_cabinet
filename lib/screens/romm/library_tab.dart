import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// Console grid with console-maker tabs, and "On device" and "Has games"
/// filters.
class LibraryTab extends StatefulWidget {
  const LibraryTab({super.key, required this.onConnect});
  final VoidCallback onConnect;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  String _maker = 'All';
  bool _hasGamesOnly = false;
  String? _refreshError;

  Future<void> _refresh() async {
    final err = await context.romm.refreshLibrary();
    if (mounted) setState(() => _refreshError = err == null ? null : '$err');
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final wide = isWide(context);
      if (!s.connected) {
        return Padding(
          padding: EdgeInsets.only(top: wide ? 80 : MediaQuery.paddingOf(context).top),
          child: EmptyState('Connect to your RomM server to see your library.',
              title: 'My library', action: 'Connect to RomM', onAction: widget.onConnect),
        );
      }
      final settings = context.services.settings;
      final enabled = sortConsoles(s.consoles.where((c) => s.store.console(c.id).enabled), settings.consoleSort);
      final sortTabs = UnderlineTabs<ConsoleSort>(
        size: wide ? 10.5 : 9.5,
        scroll: false,
        items: [for (final v in ConsoleSort.values) TabItem(v, v.label)],
        selected: settings.consoleSort,
        onSelected: (v) async {
          await settings.setConsoleSort(v);
          if (mounted) setState(() {});
        },
      );
      final makers = <String, int>{'All': enabled.length};
      for (final c in enabled) {
        makers[c.maker] = (makers[c.maker] ?? 0) + 1;
      }
      if (!makers.containsKey(_maker)) _maker = 'All';
      final consoles = enabled
          .where((c) => _maker == 'All' || c.maker == _maker)
          .map((c) => (c, s.platformFor(c)))
          .where((e) => !_hasGamesOnly || s.romCountFor(e.$1) > 0)
          .where((e) => !s.onDeviceOnly || s.localCount(e.$1.id) > 0)
          .toList();
      final totalGames = enabled.fold<int>(0, (a, c) => a + s.romCountFor(c));
      final tabs = UnderlineTabs<String>(
        items: [
          for (final e in makers.entries)
            TabItem(e.key, e.key, kicker: '${e.value}'),
        ],
        selected: _maker,
        onSelected: (m) => setState(() => _maker = m),
        size: wide ? 12 : 11,
      );
      final grid = SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: wide ? 170 : 130,
          mainAxisExtent: wide ? 196 : 128,
          mainAxisSpacing: wide ? 16 : 10,
          crossAxisSpacing: wide ? 16 : 10,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) {
            final (c, p) = consoles[i];
            return ConsoleCard(c,
                count: s.onDeviceOnly ? s.localCount(c.id) : (p == null ? null : s.romCountFor(c)),
                available: p != null,
                compact: !wide,
                onTap: () => openConsole(context, c));
          },
          childCount: consoles.length,
        ),
      );
      final unmatched = s.unmatchedPlatforms;
      final unmatchedNote = unmatched.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                BlockHeader('Not matched to a console · ${unmatched.length}'),
                const SizedBox(height: 10),
                Text(
                  'These RomM platforms have games but no console here picked them up: '
                  '${unmatched.map((x) => '${x.name} (${x.fsSlug}, ${x.romCount})').join(' · ')}. '
                  "Pick one for a console in that console's settings.",
                  style: CcType.body(12, color: Cc.dim),
                ),
              ]),
            );
      final error = _refreshError == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text('Refresh failed: $_refreshError', style: CcType.body(12, color: Cc.error)),
            );
      final empty = consoles.isEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text(
                  s.onDeviceOnly
                      ? 'No games on this device yet. Download some from a console, or check the ROM folder in Profile.'
                      : _hasGamesOnly
                          ? 'No consoles here have games yet.'
                          : 'No consoles to show.',
                  style: CcType.body(13)),
            )
          : null;

      if (wide) {
        return DesktopPage(
          onRefresh: _refresh,
          header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PageTitle('My library', code: 'LIB-01 ▾', size: 50, maxLines: 1),
            const SizedBox(height: 26),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: Align(alignment: Alignment.centerLeft, child: tabs)),
              const SizedBox(width: 16),
              sortTabs,
              const SizedBox(width: 18),
              CcButton('On device', () => s.setOnDeviceOnly(!s.onDeviceOnly),
                  height: 36, fontSize: 10, selected: s.onDeviceOnly),
              const SizedBox(width: 10),
              CcButton('Has games', () => setState(() => _hasGamesOnly = !_hasGamesOnly),
                  height: 36, fontSize: 10, selected: _hasGamesOnly),
              const SizedBox(width: 10),
              CcIconBox(Icons.refresh, _refresh, tooltip: 'Refresh library', size: 36, busy: s.refreshing),
            ]),
            if (error != null) error,
          ]),
          slivers: [
            empty != null ? SliverToBoxAdapter(child: Center(child: empty)) : grid,
            if (unmatchedNote != null) SliverToBoxAdapter(child: unmatchedNote),
            SliverPadding(
              padding: const EdgeInsets.only(top: 40),
              sliver: SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: CodeLabel('${enabled.length} consoles · $totalGames games on server'),
                ),
              ),
            ),
          ],
        );
      }

      final top = MediaQuery.paddingOf(context).top;
      return Stack(children: [
        Positioned.fill(child: GuideLines(xs: const [0.067], ys: [top + 118], height: top + 180)),
        RefreshIndicator(
          onRefresh: _refresh,
          color: Cc.accent,
          backgroundColor: Cc.ink,
          child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(19, top + 34, 12, 0),
              sliver: SliverToBoxAdapter(
                child: PageTitle(
                  'Library',
                  code: 'LIB-01 ▾',
                  size: 32,
                  maxLines: 1,
                  trailing: CcIconBox(Icons.search, () => openSearch(context), tooltip: 'Search all games', size: 44),
                ),
              ),
            ),
            SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 0, 0), sliver: SliverToBoxAdapter(child: tabs)),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  CcButton('On device', () => s.setOnDeviceOnly(!s.onDeviceOnly),
                      height: 36, fontSize: 9.5, selected: s.onDeviceOnly),
                  const SizedBox(width: 10),
                  CcButton('Has games', () => setState(() => _hasGamesOnly = !_hasGamesOnly),
                      height: 36, fontSize: 9.5, selected: _hasGamesOnly),
                  const Spacer(),
                  CcIconBox(Icons.refresh, _refresh, tooltip: 'Refresh library', size: 36, busy: s.refreshing),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              sliver: SliverToBoxAdapter(child: Align(alignment: Alignment.centerLeft, child: sortTabs)),
            ),
            if (error != null)
              SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 18), sliver: SliverToBoxAdapter(child: error)),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.paddingOf(context).bottom + 24),
              sliver: empty != null ? SliverToBoxAdapter(child: empty) : grid,
            ),
            if (unmatchedNote != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(18, 0, 18, MediaQuery.paddingOf(context).bottom + 24),
                sliver: SliverToBoxAdapter(child: unmatchedNote),
              ),
          ]),
        ),
      ]);
    });
  }
}
