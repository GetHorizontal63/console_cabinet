import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/pc_library.dart';
import '../ui/cc_widgets.dart';
import '../ui/romm_widgets.dart';
import '../ui/theme.dart';

enum _Sort {
  name('Name'),
  played('Recently played');

  const _Sort(this.label);
  final String label;
}

/// Windows: installed Steam, GOG and Epic games in one grid. Click a game to
/// start it through its store (Steam, Epic) or straight from its folder (GOG).
class PcGamesTab extends StatefulWidget {
  const PcGamesTab({super.key});

  @override
  State<PcGamesTab> createState() => _PcGamesTabState();
}

class _PcGamesTabState extends State<PcGamesTab> {
  final _q = TextEditingController();
  PcStore? _store;
  _Sort _sort = _Sort.name;
  bool _started = false;
  bool _prompting = false;

  PcLibrary get pc => context.services.pc;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || !PcLibrary.supported) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// Finds each store at its default place; asks about the ones that aren't there.
  Future<void> _start() async {
    await pc.detect();
    if (!mounted) return;
    await _askMissing();
    await pc.scan();
  }

  Future<void> _askMissing() async {
    if (_prompting) return;
    _prompting = true;
    try {
      for (final s in pc.needsFolder) {
        if (!mounted) return;
        await _askFolder(s, notFound: true);
      }
    } finally {
      _prompting = false;
    }
  }

  /// Asks where [s] lives. Returns once a folder is saved, the store is marked
  /// unused, or the dialog is dismissed (asked again next time).
  Future<void> _askFolder(PcStore s, {bool notFound = false}) async {
    String? problem;
    while (mounted) {
      final msg = problem;
      final choice = await showDialog<String>(
        context: context,
        builder: (ctx) => CcDialog(
          kicker: s.label,
          title: notFound ? '${s.label} not found' : s.folderLabel,
          body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (notFound)
              Text("It isn't in the usual place on this PC. Choose its folder, or skip it if you don't use ${s.label}.",
                  style: CcType.body(12, color: Cc.dim)),
            if (notFound) const SizedBox(height: 8),
            Text(s.folderHelp, style: CcType.body(11.5, color: Cc.mute)),
            if (msg != null) ...[
              const SizedBox(height: 10),
              Text(msg, style: CcType.body(11.5, color: Cc.error)),
            ],
          ]),
          actions: [
            CcButton("I don't use ${s.label}", () => Navigator.pop(ctx, 'skip'), height: 38, fontSize: 10),
            CcButton('Choose folder', () => Navigator.pop(ctx, 'pick'),
                kind: CcButtonKind.inverse, icon: Icons.folder_open, height: 38, fontSize: 10),
          ],
        ),
      );
      if (choice == 'skip') {
        await pc.skip(s);
        return;
      }
      if (choice != 'pick') return;
      final dir = await FilePicker.getDirectoryPath(dialogTitle: s.folderLabel);
      if (dir == null) return;
      if (PcLibrary.validFolder(s, dir)) {
        await pc.setFolder(s, dir);
        return;
      }
      problem = s == PcStore.steam ? 'No steamapps folder in $dir.' : "Can't open $dir.";
    }
  }

  Future<void> _launch(PcGame g) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text('Starting ${g.title}…'), duration: const Duration(seconds: 2)));
    try {
      await pc.launch(g);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text("Couldn't start ${g.title}: ${'$e'.replaceFirst('Bad state: ', '')}")));
    }
  }

  List<PcGame> _shown() {
    final q = _q.text.trim().toLowerCase();
    final list = pc.games
        .where((g) => (_store == null || g.store == _store) && (q.isEmpty || g.title.toLowerCase().contains(q)))
        .toList();
    if (_sort == _Sort.played) {
      list.sort((a, b) {
        final x = a.lastPlayed, y = b.lastPlayed;
        if (x == null && y == null) return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        if (x == null) return 1;
        if (y == null) return -1;
        return y.compareTo(x);
      });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    if (!PcLibrary.supported) {
      return const EmptyState('PC games from Steam, GOG and Epic can be launched from the Windows app.', title: 'PC games');
    }
    return ListenableBuilder(
      listenable: Listenable.merge([pc, _q]),
      builder: (context, _) => wide ? _desktop(context) : _mobile(context),
    );
  }

  // ---------------------------------------------------------------- pieces

  Widget _tabs(double size) {
    int count(PcStore? s) => pc.games.where((g) => s == null || g.store == s).length;
    return UnderlineTabs<PcStore?>(
      items: [
        TabItem<PcStore?>(null, 'All', kicker: '${count(null)}'),
        for (final s in PcStore.values)
          if (pc.state(s) == PcStoreState.found) TabItem<PcStore?>(s, s.label, kicker: '${count(s)}'),
      ],
      selected: _store,
      onSelected: (s) => setState(() => _store = s),
      size: size,
    );
  }

  Widget _sortButton({required bool mobile}) => PopupMenuButton<_Sort>(
        tooltip: 'Sort',
        initialValue: _sort,
        color: Cc.raised,
        onSelected: (v) => setState(() => _sort = v),
        itemBuilder: (_) => [
          for (final v in _Sort.values)
            PopupMenuItem(value: v, child: Text(v.label.toUpperCase(), style: CcType.label(11, color: Cc.fg))),
        ],
        child: mobile
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('SORT: ${_sort.label.toUpperCase()}', style: CcType.label(9.5, color: Cc.dim)),
              )
            : IgnorePointer(child: CcButton('Sort: ${_sort.label}', () {}, height: 38, fontSize: 10)),
      );

  Widget _search() => CcField(null, _q, hint: 'Search PC games', prefixIcon: Icons.search);

  Widget _refresh({double size = 38}) =>
      CcIconBox(Icons.refresh, pc.scanning ? null : pc.scan, tooltip: 'Rescan stores', size: size, busy: pc.scanning);

  /// One block per store: its folder, game count and buttons to change it.
  Widget _storeBlock(PcStore s) {
    final st = pc.state(s);
    final n = pc.games.where((g) => g.store == s).length;
    final err = pc.errors[s];
    return SettingBlock(
      title: s.label,
      subtitle: switch (st) {
        PcStoreState.found => err ?? '${pc.folder(s)} · $n game${n == 1 ? '' : 's'}',
        PcStoreState.missing => 'Folder not set',
        PcStoreState.skipped => 'Not used',
      },
      subtitleColor: err != null ? Cc.error : (st == PcStoreState.missing ? Cc.warn : null),
      trailing: CcButton(st == PcStoreState.found ? 'Change' : 'Set folder', () => _askFolder(s),
          height: 32, fontSize: 9.5),
    );
  }

  Widget _grid(List<PcGame> games, {required bool wide}) {
    if (!pc.scanned) return const SliverToBoxAdapter(child: Loading(height: 200));
    if (games.isEmpty) {
      final none = pc.games.isEmpty;
      return SliverToBoxAdapter(
        child: EmptyState(
          none
              ? (PcStore.values.every((s) => pc.state(s) != PcStoreState.found)
                  ? 'Set the folder of at least one store to see its games.'
                  : 'No installed games found in your Steam, GOG or Epic folders.')
              : 'No matches.',
          title: none ? 'No PC games' : null,
          action: pc.needsFolder.isNotEmpty ? 'Set store folders' : null,
          onAction: pc.needsFolder.isNotEmpty ? _askMissing : null,
        ),
      );
    }
    return SliverGrid(
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: wide ? 170 : 130,
        mainAxisExtent: wide ? 250 : 190,
        crossAxisSpacing: wide ? 16 : 10,
        mainAxisSpacing: wide ? 16 : 10,
      ),
      delegate: SliverChildBuilderDelegate(
        (context, i) {
          final g = games[i];
          return Poster(
            title: g.title,
            kicker: g.store.label,
            titleSize: wide ? 10.5 : 9.5,
            art: _PcArt(g, pc),
            onTap: () => _launch(g),
          );
        },
        childCount: games.length,
      ),
    );
  }

  Widget? _lastPlayedLine() {
    final g = pc.lastPlayed;
    if (g == null) return null;
    return Row(children: [
      const TargetDot(size: 11),
      const SizedBox(width: 10),
      Flexible(
        child: Text('LAST PLAYED · ${g.title.toUpperCase()}',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.label(10.5, color: Cc.fg)),
      ),
      const SizedBox(width: 12),
      CcButton('Play', () => _launch(g), kind: CcButtonKind.accent, icon: Icons.play_arrow, height: 32, fontSize: 9.5),
    ]);
  }

  // --------------------------------------------------------------- desktop

  Widget _desktop(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final side = (w * 0.08).clamp(40.0, 200.0).toDouble();
    final games = _shown();
    final last = _lastPlayedLine();
    final railW = (w * 0.22).clamp(260.0, 340.0).toDouble();
    return Stack(children: [
      Positioned.fill(child: GuideLines(xs: const [0.266], ys: const [198], height: 300)),
      CustomScrollView(slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(w * 0.266 - 8, 150, side, 0),
          sliver: SliverToBoxAdapter(
            child: PageTitle('PC games',
                code: 'PC-01 ▾',
                second: '${pc.games.length} installed · Steam · GOG · Epic',
                size: 50,
                maxLines: 1),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 40, side, 0),
          sliver: SliverToBoxAdapter(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(child: Align(alignment: Alignment.centerLeft, child: _tabs(12))),
                    const SizedBox(width: 16),
                    SizedBox(width: 240, child: _search()),
                    const SizedBox(width: 10),
                    _sortButton(mobile: false),
                    const SizedBox(width: 10),
                    _refresh(),
                  ]),
                  if (last != null) ...[const SizedBox(height: 22), last],
                ]),
              ),
              const SizedBox(width: 32),
              SizedBox(
                width: railW,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const BlockHeader('Stores'),
                  const SizedBox(height: 12),
                  for (final s in PcStore.values) ...[_storeBlock(s), const SizedBox(height: 8)],
                ]),
              ),
            ]),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 30, side, 100),
          sliver: _grid(games, wide: true),
        ),
      ]),
    ]);
  }

  // ---------------------------------------------------------------- mobile

  Widget _mobile(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final games = _shown();
    final last = _lastPlayedLine();
    return Stack(children: [
      Positioned.fill(child: GuideLines(xs: const [0.067], ys: [top + 118], height: top + 180)),
      CustomScrollView(slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(19, top + 34, 12, 0),
          sliver: SliverToBoxAdapter(
            child: PageTitle('PC games', code: 'PC-01 ▾', size: 32, maxLines: 1, trailing: _refresh(size: 44)),
          ),
        ),
        SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 0, 0), sliver: SliverToBoxAdapter(child: _tabs(11))),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
          sliver: SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _search(),
              Align(alignment: Alignment.centerRight, child: _sortButton(mobile: true)),
              if (last != null) ...[last, const SizedBox(height: 14)],
            ]),
          ),
        ),
        SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 18), sliver: _grid(games, wide: false)),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(18, 28, 18, MediaQuery.paddingOf(context).bottom + 24),
          sliver: SliverToBoxAdapter(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const BlockHeader('Stores', size: 11.5),
              const SizedBox(height: 10),
              for (final s in PcStore.values) ...[_storeBlock(s), const SizedBox(height: 8)],
            ]),
          ),
        ),
      ]),
    ]);
  }
}

/// A PC game's cover: Steam's cached art from disk, or the store art from the web.
class _PcArt extends StatelessWidget {
  const _PcArt(this.game, this.pc);
  final PcGame game;
  final PcLibrary pc;

  @override
  Widget build(BuildContext context) {
    final fallback = CoverArt(null, title: game.title);
    return FutureBuilder<String?>(
      future: pc.art(game),
      builder: (context, snap) {
        final src = snap.data;
        if (src == null) {
          return snap.connectionState == ConnectionState.done ? fallback : Container(color: Cc.panel);
        }
        Widget err(BuildContext _, Object _, StackTrace? _) => fallback;
        return src.startsWith('http')
            ? Image.network(src, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: err)
            : Image.file(File(src), fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: err);
      },
    );
  }
}
