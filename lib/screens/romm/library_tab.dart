import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../romm/device_library.dart';
import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// The games on this device: everything in the console folders, matched to
/// RomM for names and art. Built from the folders, never from the server's
/// full list, so it opens fast. Consoles (the next tab) is where new games
/// come from.
class LibraryTab extends StatefulWidget {
  const LibraryTab({super.key, required this.onConnect});
  final VoidCallback onConnect;

  @override
  State<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends State<LibraryTab> {
  String _console = '';
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final wide = isWide(context);
      if (!s.connected) {
        return Padding(
          padding: EdgeInsets.only(top: wide ? 80 : MediaQuery.paddingOf(context).top),
          child: EmptyState('Connect to your RomM server to see the games on this device with their names and art.',
              title: 'My library', action: 'Connect to RomM', onAction: widget.onConnect),
        );
      }
      final device = s.device..ensure();
      return ListenableBuilder(listenable: device, builder: (context, _) => _page(context, device, wide));
    });
  }

  Widget _page(BuildContext context, DeviceLibrary device, bool wide) {
    final settings = context.services.settings;
    final all = device.games;
    final counts = <String, int>{};
    for (final g in all) {
      counts[g.console.id] = (counts[g.console.id] ?? 0) + 1;
    }
    final consoles = sortConsoles(
        {for (final g in all) g.console.id: g.console}.values, settings.consoleSort);
    if (_console.isNotEmpty && !counts.containsKey(_console)) _console = '';
    final q = _query.toLowerCase();
    final shown = [
      for (final g in all)
        if ((_console.isEmpty || g.console.id == _console) && (q.isEmpty || g.title.toLowerCase().contains(q))) g,
    ];

    final tabs = UnderlineTabs<String>(
      items: [
        TabItem('', 'All', kicker: '${all.length}'),
        for (final c in consoles) TabItem(c.id, c.shortName, kicker: '${counts[c.id]}'),
      ],
      selected: _console,
      onSelected: (v) => setState(() => _console = v),
      size: wide ? 12 : 11,
    );
    final search = CcField(null, _search,
        hint: 'Search your games', prefixIcon: Icons.search, onChanged: (v) => setState(() => _query = v.trim()));
    final refresh = CcIconBox(Icons.refresh, device.loading ? null : () => device.refresh(),
        tooltip: 'Look through the folders again', size: 36, busy: device.loading);
    final status = CodeLabel(device.loading
        ? 'MATCHING ${all.where((g) => g.pending).length} FILES WITH ROMM…'
        : '${all.length} GAMES ON THIS DEVICE');

    final gap = wide ? 16.0 : 10.0;
    final Widget body = shown.isEmpty
        ? SliverToBoxAdapter(
            child: device.loading && all.isEmpty
                ? const Loading(height: 200)
                : Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: all.isEmpty
                        ? EmptyState('No games on this device yet. Find some in Consoles, or check the ROMs folder in Profile.',
                            action: 'Browse consoles', onAction: () => ShellNav.tab.value = ShellTab.consoles)
                        : EmptyState('No matches for "$_query".'),
                  ),
          )
        : SliverGrid(
            gridDelegate: squareGrid(extent: wide ? 210 : 160, gap: gap),
            delegate: SliverChildBuilderDelegate(
              (context, i) => CoverCell(
                consoleId: shown[i].console.id,
                child: DevicePoster(shown[i], titleSize: wide ? 11 : 9.5),
              ),
              childCount: shown.length,
            ),
          );

    if (wide) {
      return DesktopPage(
        onRefresh: () => device.refresh(),
        header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PageTitle('My library', code: 'LIB-01 ▾', second: 'On this device', size: 50, maxLines: 1),
          const SizedBox(height: 26),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: tabs)),
            const SizedBox(width: 16),
            SizedBox(width: 260, child: search),
            const SizedBox(width: 10),
            refresh,
          ]),
          const SizedBox(height: 10),
          status,
        ]),
        slivers: [body],
      );
    }

    final top = MediaQuery.paddingOf(context).top;
    return RefreshIndicator(
      onRefresh: () => device.refresh(),
      color: Cc.accent,
      backgroundColor: Cc.ink,
      child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(19, top + 34, 12, 0),
          sliver: SliverToBoxAdapter(
            child: PageTitle('Library',
                code: 'LIB-01 ▾',
                size: 32,
                maxLines: 1,
                trailing: CcIconBox(Icons.search, () => openSearch(context), tooltip: 'Search all games', size: 44)),
          ),
        ),
        SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 0, 0), sliver: SliverToBoxAdapter(child: tabs)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          sliver: SliverToBoxAdapter(
            child: Row(children: [Expanded(child: search), const SizedBox(width: 10), refresh]),
          ),
        ),
        SliverPadding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 0), sliver: SliverToBoxAdapter(child: status)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(18, 16, 18, MediaQuery.paddingOf(context).bottom + 24),
          sliver: body,
        ),
      ]),
    );
  }
}

/// A game on this device. Matched games play on tap like everywhere else
/// (long press for the page); files RomM doesn't know still play, under
/// their cleaned-up file name.
class DevicePoster extends StatelessWidget {
  const DevicePoster(this.game, {required this.titleSize});
  final DeviceGame game;
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final rom = game.rom;
    if (rom != null) {
      return GroupPoster(GameGroup('dev${rom.id}', [rom]),
          consoleId: game.console.id, titleSize: titleSize, consoleBadge: true);
    }
    return Poster(
      title: game.title,
      kicker: game.pending ? 'Looking up…' : 'Not in RomM',
      titleSize: titleSize,
      badge: ConsoleBadge(game.console, size: titleSize),
      onTap: () => playGame(context, _localRom(game), game.console),
    );
  }

  /// Enough of a game for the launcher, which finds the file by name.
  static Rom _localRom(DeviceGame g) => Rom.fromHistoryJson({'id': 0, 'name': g.title, 'fs_name': g.file.name});
}
