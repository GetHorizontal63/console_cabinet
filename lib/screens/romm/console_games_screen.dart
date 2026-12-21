import 'dart:async';

import 'package:flutter/material.dart';

import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

enum _Sort {
  name('Name', 'name', 'asc'),
  newest('Recently added', 'id', 'desc'),
  size('Largest', 'fs_size_bytes', 'desc');

  const _Sort(this.label, this.field, this.dir);
  final String label;
  final String field;
  final String dir;
}

/// Every game RomM has for one console: grouped versions, ownership, filters,
/// search, sort, infinite scroll and "Download all missing".
class ConsoleGamesScreen extends StatefulWidget {
  const ConsoleGamesScreen({super.key, required this.consoleId});
  final String consoleId;

  @override
  State<ConsoleGamesScreen> createState() => _ConsoleGamesScreenState();
}

class _ConsoleGamesScreenState extends State<ConsoleGamesScreen> {
  final _roms = <Rom>[];
  final _scroll = ScrollController();
  final _searchCtl = TextEditingController();
  Timer? _debounce;
  String _query = '';
  _Sort _sort = _Sort.name;
  int _filter = 0; // 0 all, 1 on device, 2 missing
  int _total = 0;
  bool _loading = false;
  String? _error;
  String? _loadedFor;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 600 && _roms.length < _total) _loadPage(reset: false);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchCtl.dispose();
    super.dispose();
  }

  void _maybeReload(int? platformId, int libVersion) {
    final key = '$platformId|$_query|${_sort.name}|$libVersion';
    if (key == _loadedFor) return;
    _loadedFor = key;
    scheduleMicrotask(() {
      if (mounted) _loadPage(reset: true);
    });
  }

  Future<void> _loadPage({required bool reset}) async {
    final s = context.romm;
    final console = s.consoleById(widget.consoleId);
    final p = console == null ? null : s.platformFor(console);
    final api = s.client;
    if (p == null || api == null) return;
    if (_loading && !reset) return;
    final gen = reset ? ++_gen : _gen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await api.roms(
        platformId: p.id,
        search: _query,
        offset: reset ? 0 : _roms.length,
        limit: 80,
        orderBy: _sort.field,
        orderDir: _sort.dir,
      );
      if (!mounted || gen != _gen) return;
      setState(() {
        if (reset) _roms.clear();
        final have = _roms.map((r) => r.id).toSet();
        _roms.addAll(page.items.where((r) => have.add(r.id)));
        _total = page.total;
      });
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = '$e');
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _query = q.trim());
    });
  }

  Future<void> _downloadAllMissing() async {
    final s = context.romm;
    final console = s.consoleById(widget.consoleId)!;
    final p = s.platformFor(console);
    final api = s.client;
    if (p == null || api == null) return;
    var cancelled = false;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CcDialog(
        kicker: console.shortName,
        title: 'Checking library',
        body: const TrackLine(null),
        actions: [CcButton('Cancel', () => Navigator.of(context).pop(), height: 38, fontSize: 10)],
      ),
    ).then((_) => cancelled = true);
    final all = <Rom>[];
    String? err;
    try {
      var off = 0;
      while (true) {
        final page = await api.roms(platformId: p.id, offset: off, limit: 500);
        all.addAll(page.items);
        off += page.items.length;
        if (page.items.isEmpty || off >= page.total) break;
      }
    } catch (e) {
      err = '$e';
    }
    // Backed out of the "Checking" dialog: drop it.
    if (!mounted || cancelled) return;
    Navigator.of(context).pop();
    if (err != null) setState(() => _error = err);
    // One (preferred) version per game, skipping games already on this console.
    final list = groupRoms(all.where(s.shown))
        .where((g) => !s.ownership(g.versions, console.id).here)
        .map((g) => g.primary)
        .toList();
    final size = list.fold<int>(0, (a, r) => a + r.sizeBytes);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => CcDialog(
        kicker: console.shortName,
        title: 'Download ${list.length} games?',
        body: Text(
            list.isEmpty
                ? 'Everything for ${console.shortName} is already on this device.'
                : 'One version per game (USA/World preferred), about ${formatBytes(size)}. '
                    'Downloads run two at a time in the background.',
            style: CcType.body(12, color: Cc.dim)),
        actions: [
          CcButton('Cancel', () => Navigator.pop(ctx, false), height: 38, fontSize: 10),
          CcButton('Download', list.isEmpty ? null : () => Navigator.pop(ctx, true),
              kind: CcButtonKind.accent, height: 38, fontSize: 10),
        ],
      ),
    );
    if (ok == true && mounted) await downloadMany(context, list, console.id);
  }

  Future<void> _refresh() async {
    final err = await context.romm.refreshLibrary();
    if (err != null && mounted) setState(() => _error = '$err');
  }

  Future<void> _showUnidentified() async {
    final s = context.romm;
    await s.store.setShowUnidentified(true);
    await s.settingsChanged();
  }

  Widget _sortButton({required bool mobile}) => PopupMenuButton<_Sort>(
        tooltip: 'Sort',
        initialValue: _sort,
        onSelected: (v) => setState(() => _sort = v),
        itemBuilder: (_) => [for (final v in _Sort.values) PopupMenuItem(value: v, child: Text(v.label.toUpperCase()))],
        child: mobile
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('SORT: ${_sort.label.toUpperCase()}', style: CcType.label(9.5, color: Cc.dim)),
              )
            : IgnorePointer(child: CcButton('Sort: ${_sort.label}', () {}, height: 38, fontSize: 10)),
      );

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final console = s.consoleById(widget.consoleId);
      if (console == null) {
        return const PushedFrame(active: ShellTab.library, child: EmptyState('Unknown console'));
      }
      final platform = s.platformFor(console);
      _maybeReload(platform?.id, s.libraryVersion);
      final wide = isWide(context);

      final hiddenCount = s.store.showUnidentified ? 0 : _roms.where((r) => !r.identified).length;
      // Versions of the same game collapse into one tile; the game page lets the user choose.
      final groups = groupRoms(_roms.where(s.shown));
      final owned = {for (final g in groups) g.key: s.ownership(g.versions, console.id)};
      final onDevice = owned.values.where((o) => o.here).length;
      final more = _roms.length < _total ? '+' : '';
      final shown = groups.where((g) {
        final here = owned[g.key]?.here == true;
        return switch (_filter) { 1 => here, 2 => !here, _ => true };
      }).toList();

      // Hidden (unidentified) games can leave a page with too few tiles to scroll; keep fetching.
      if (!_loading && _error == null && shown.length < 24 && _roms.length < _total) {
        scheduleMicrotask(() {
          if (mounted) _loadPage(reset: false);
        });
      }

      final counts = [
        '${groups.length}$more',
        '$onDevice',
        '${groups.length - onDevice}$more',
      ];
      final subtitle = platform == null
          ? 'Not found on server'
          : '${groups.length}$more games · $onDevice on device';
      final folderNote = [
        'Saves to ${s.folderFor(console)}',
        if (s.unzipFor(console)) 'unzips archives',
      ].join(' · ');

      final notes = <Widget>[
        if (!s.store.hasRomsRoot)
          Text('Games download to ${s.folderFor(console)}. Choose your ROMs folder in Profile.',
              style: CcType.body(12, color: Cc.warn)),
        if (_error != null) Text(_error!, style: CcType.body(12, color: Cc.error)),
        if (hiddenCount > 0)
          Row(children: [
            Flexible(
              child: Text('$hiddenCount unidentified ${hiddenCount == 1 ? 'game' : 'games'} hidden',
                  style: CcType.body(12, color: Cc.faint)),
            ),
            TextButton(onPressed: _showUnidentified, child: Text('SHOW', style: CcType.label(10, color: Cc.accent))),
          ]),
      ];

      Widget body(double gap, double maxTile, double tileH, double titleSize) {
        if (platform == null) {
          return SliverToBoxAdapter(
            child: EmptyState(
              'RomM has no platform matching ${console.name}. Pick one manually in console settings.',
              action: 'Console settings',
              onAction: () => openConsoleSettings(context, console),
            ),
          );
        }
        if (_roms.isEmpty && _loading) return const SliverToBoxAdapter(child: Loading(height: 200));
        if (shown.isEmpty && !_loading && hiddenCount > 0 && _roms.length >= _total) {
          return SliverToBoxAdapter(
            child: EmptyState("Every game here is unidentified in RomM, so they're hidden.",
                action: 'Show unidentified games', onAction: _showUnidentified),
          );
        }
        if (shown.isEmpty && !_loading) {
          return SliverToBoxAdapter(
            child: EmptyState(_query.isNotEmpty ? 'No matches for "$_query".' : 'Nothing here yet.'),
          );
        }
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: maxTile,
            mainAxisExtent: tileH,
            crossAxisSpacing: gap,
            mainAxisSpacing: gap,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) {
              if (i >= shown.length) return const Loading();
              final g = shown[i];
              return GroupPoster(g, consoleId: console.id, titleSize: titleSize, onTap: () => openGame(context, g));
            },
            childCount: shown.length + (_loading ? 1 : 0),
          ),
        );
      }

      final search = CcField(
        null,
        _searchCtl,
        hint: 'Search ${console.shortName} games',
        prefixIcon: Icons.search,
        onChanged: _onQuery,
        action: TextInputAction.search,
      );

      if (wide) {
        final w = MediaQuery.sizeOf(context).width;
        final left = (w * 0.182).clamp(120.0, 360.0).toDouble();
        return PushedFrame(
          active: ShellTab.library,
          child: Stack(children: [
            Positioned.fill(child: GuideLines(xs: const [0.165], ys: const [182])),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: CustomScrollView(controller: _scroll, slivers: [
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(left - 31, 136, 24, 0),
                    sliver: SliverToBoxAdapter(
                      child: PageTitle(console.name,
                          code: 'Platform ${console.shortName} ▾', second: subtitle, size: 44, maxLines: 1),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(left, 30, 24, 0),
                    sliver: SliverToBoxAdapter(
                      child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        SizedBox(width: 300, child: search),
                        _sortButton(mobile: false),
                        CcButton('Download all missing', platform == null ? null : _downloadAllMissing,
                            kind: CcButtonKind.accent, height: 38, fontSize: 10),
                        CcIconBox(Icons.settings_outlined, () => openConsoleSettings(context, console),
                            tooltip: 'Console settings'),
                        CcIconBox(Icons.refresh, _refresh, tooltip: 'Refresh library', busy: s.refreshing),
                      ]),
                    ),
                  ),
                  if (notes.isNotEmpty)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(left, 14, 24, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          for (final n in notes) Padding(padding: const EdgeInsets.only(bottom: 6), child: n),
                        ]),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(left, 28, 24, 100),
                    sliver: body(16, 170, 181, 10.5),
                  ),
                ]),
              ),
              // Filter rail: the chosen filter is the large accent block.
              SizedBox(
                width: 220,
                child: Padding(
                  padding: const EdgeInsets.only(top: 336),
                  child: Column(children: [
                    for (final (i, label) in const ['All', 'Missing', 'On device'].indexed)
                      _RailBlock(
                        '${label.toUpperCase()} · ${counts[i == 1 ? 2 : i == 2 ? 1 : 0]}',
                        selected: _filter == (i == 1 ? 2 : i == 2 ? 1 : 0),
                        onTap: () => setState(() => _filter = i == 1 ? 2 : i == 2 ? 1 : 0),
                      ),
                  ]),
                ),
              ),
            ]),
            Positioned(right: 74, bottom: 26, child: CodeLabel(folderNote)),
          ]),
        );
      }

      final top = MediaQuery.paddingOf(context).top;
      return PushedFrame(
        active: ShellTab.library,
        action: CcButton('Download all missing', platform == null ? null : _downloadAllMissing,
            kind: CcButtonKind.accent, height: 46, fontSize: 10, expand: true),
        child: Stack(children: [
          Positioned.fill(child: GuideLines(xs: const [0.067])),
          CustomScrollView(controller: _scroll, slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(19, top + 22, 12, 0),
              sliver: SliverToBoxAdapter(
                child: PageTitle(
                  console.name,
                  code: 'Platform ${console.shortName} ▾',
                  second: subtitle,
                  size: 28,
                  trailing: PopupMenuButton<int>(
                    tooltip: 'More options',
                    onSelected: (v) => v == 0 ? _refresh() : openConsoleSettings(context, console),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 0, child: Text('REFRESH')),
                      PopupMenuItem(value: 1, child: Text('CONSOLE SETTINGS')),
                    ],
                    child: IgnorePointer(child: CcIconBox(Icons.more_vert, () {}, tooltip: 'More options', size: 44)),
                  ),
                ),
              ),
            ),
            SliverPadding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 0), sliver: SliverToBoxAdapter(child: search)),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
              sliver: SliverToBoxAdapter(
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: UnderlineTabs<int>(
                      size: 11,
                      items: [
                        TabItem(0, 'All · ${counts[0]}'),
                        TabItem(1, 'On device · ${counts[1]}'),
                        TabItem(2, 'Missing · ${counts[2]}'),
                      ],
                      selected: _filter,
                      onSelected: (v) => setState(() => _filter = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _sortButton(mobile: true),
                ]),
              ),
            ),
            if (notes.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final n in notes) Padding(padding: const EdgeInsets.only(bottom: 6), child: n),
                  ]),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(18, 18, 18, PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
              sliver: body(10, 130, 150, 9.5),
            ),
          ]),
        ]),
      );
    });
  }
}

/// One filter in the desktop rail: chosen = large accent block, others greyscale.
class _RailBlock extends StatelessWidget {
  const _RailBlock(this.text, {required this.selected, required this.onTap});
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final w = selected ? 180.0 : 146.0;
    final h = selected ? 88.0 : 72.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: selected,
        button: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: w,
          height: h,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: selected
                  ? [Cc.accent, Cc.accentInto(0.4)]
                  : [Color.lerp(Cc.bg, Cc.glowTop, 0.9)!, Color.lerp(Cc.bg, Cc.glowTop, 0.25)!],
            ),
            border: selected ? Border.symmetric(horizontal: BorderSide(color: Cc.accent, width: 2)) : null,
            boxShadow: selected ? Cc.glow(0.45, 26) : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: Align(
                alignment: Alignment.bottomRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 10, 8),
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: selected
                          ? CcType.display(15, color: Cc.onAccent, spacing: 0.06)
                          : CcType.label(11, color: Cc.dim)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
