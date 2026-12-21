import 'dart:async';

import 'package:flutter/material.dart';

import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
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
/// Ported from romm_to_esde_downloader's ConsoleScreen.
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
  int _filter = 0; // 0 all, 1 on device, 2 not on device
  bool _showSearch = false;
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
      builder: (_) => const AlertDialog(
        title: Text('Checking library…'),
        content: SizedBox(height: 60, child: Loading()),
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
      builder: (ctx) => AlertDialog(
        title: Text('Download ${list.length} games?'),
        content: Text(list.isEmpty
            ? 'Everything for ${console.shortName} is already on this device.'
            : 'One version per game (USA/World preferred), about ${formatBytes(size)}. '
                'Downloads run two at a time in the background.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Xb.textDim))),
          TextButton(onPressed: list.isEmpty ? null : () => Navigator.pop(ctx, true), child: const Text('Download')),
        ],
      ),
    );
    if (ok == true && mounted) await downloadMany(context, list, console.id);
  }

  Future<void> _refresh() async {
    final err = await context.romm.refreshLibrary();
    if (err != null && mounted) setState(() => _error = '$err');
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final console = s.consoleById(widget.consoleId);
      if (console == null) return const Scaffold(body: EmptyState('Unknown console'));
      final platform = s.platformFor(console);
      _maybeReload(platform?.id, s.libraryVersion);
      final wide = isWide(context);
      final accent = accentFor(console);
      final t = Theme.of(context).textTheme;

      final hiddenCount = s.store.showUnidentified ? 0 : _roms.where((r) => !r.identified).length;
      // Versions of the same game collapse into one tile; the game page lets the user choose.
      final groups = groupRoms(_roms.where(s.shown));
      final owned = {for (final g in groups) g.key: s.ownership(g.versions, console.id)};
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

      Widget chips() => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (i, l) in const ['All', 'On device', 'Not on device'].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                ChoiceChip(label: Text(l), selected: _filter == i, onSelected: (_) => setState(() => _filter = i)),
              ],
            ]),
          );
      Widget searchField() => TextField(
            controller: _searchCtl,
            autofocus: true,
            onChanged: _onQuery,
            decoration: InputDecoration(
              hintText: 'Search ${console.shortName} games',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
            ),
          );

      final setupMsg = s.store.hasRomsRoot
          ? null
          : 'Games download to ${s.folderFor(console)}. Choose your ROMs folder in Profile.';

      final body = platform == null
          ? EmptyState(
              'RomM has no platform matching ${console.name}. Pick one manually in console settings.',
              action: 'Console settings',
              onAction: () => openConsoleSettings(context, console),
            )
          : _roms.isEmpty && _loading
              ? const Loading()
              : shown.isEmpty && !_loading && hiddenCount > 0 && _roms.length >= _total
                  ? EmptyState(
                      "Every game here is unidentified in RomM, so they're hidden.",
                      action: 'Show unidentified games',
                      onAction: () async {
                        await s.store.setShowUnidentified(true);
                        await s.settingsChanged();
                      },
                    )
                  : shown.isEmpty && !_loading
                      ? EmptyState(_query.isNotEmpty ? 'No matches for "$_query"' : 'Nothing here yet')
                      : GridView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.all(16),
                          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: wide ? 140 : 130,
                            childAspectRatio: 3 / 4,
                            crossAxisSpacing: 12,
                            mainAxisSpacing: 12,
                          ),
                          itemCount: shown.length + (_loading ? 1 : 0),
                          itemBuilder: (context, i) {
                            if (i >= shown.length) return const Loading();
                            final g = shown[i];
                            final rom = g.primary;
                            return GameTile(
                              title: rom.name,
                              subtitle: g.subtitle(rom.regions.firstOrNull),
                              coverUrl: s.coverFor(rom),
                              accent: accent,
                              own: owned[g.key]!,
                              job: activeJob(context.downloads, g.ids),
                              onTap: () => openGame(context, g),
                            );
                          },
                        );

      return Scaffold(
        body: Column(children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Xb.green.withValues(alpha: 0.16), Colors.transparent],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(children: [
                  Row(children: [
                    const BackButton(),
                    ConsoleIcon(console, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(console.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: console.name.length > 18 ? t.titleMedium : t.titleLarge),
                        Text(
                          platform == null
                              ? 'Not found on server'
                              : '${groups.length}${_roms.length < _total ? '+' : ''} games · '
                                  '${owned.values.where((o) => o.here).length} on device',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.labelMedium?.copyWith(color: Xb.textDim),
                        ),
                      ]),
                    ),
                    if (wide) ...[
                      Flexible(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: chips())),
                      if (_showSearch) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300), child: searchField()),
                    ],
                    IconButton(
                      tooltip: 'Search',
                      icon: const Icon(Icons.search),
                      onPressed: () => setState(() {
                        _showSearch = !_showSearch;
                        if (!_showSearch && _query.isNotEmpty) {
                          _searchCtl.clear();
                          _query = '';
                        }
                      }),
                    ),
                    PopupMenuButton<_Sort>(
                      tooltip: 'Sort',
                      icon: const Icon(Icons.sort),
                      initialValue: _sort,
                      onSelected: (v) => setState(() => _sort = v),
                      itemBuilder: (_) => [for (final v in _Sort.values) PopupMenuItem(value: v, child: Text(v.label))],
                    ),
                    PopupMenuButton<int>(
                      tooltip: 'More',
                      onSelected: (v) {
                        if (v == 0) {
                          _downloadAllMissing();
                        } else if (v == 1) {
                          _refresh();
                        } else {
                          openConsoleSettings(context, console);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 0, child: ListTile(leading: Icon(Icons.download), title: Text('Download all missing'))),
                        PopupMenuItem(value: 1, child: ListTile(leading: Icon(Icons.refresh), title: Text('Refresh'))),
                        PopupMenuItem(
                            value: 2, child: ListTile(leading: Icon(Icons.settings), title: Text('Console settings'))),
                      ],
                    ),
                  ]),
                  if (!wide) ...[
                    if (_showSearch)
                      Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: searchField()),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: chips()),
                  ],
                ]),
              ),
            ),
          ),
          if (setupMsg != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(setupMsg, style: t.bodySmall?.copyWith(color: Xb.gold)),
            ),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(_error!, style: const TextStyle(color: Xb.error))),
          if (hiddenCount > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Expanded(
                  child: Text('$hiddenCount unidentified ${hiddenCount == 1 ? 'game' : 'games'} hidden',
                      style: t.labelMedium?.copyWith(color: Xb.textFaint)),
                ),
                TextButton(
                  onPressed: () async {
                    await s.store.setShowUnidentified(true);
                    await s.settingsChanged();
                  },
                  child: const Text('Show'),
                ),
              ]),
            ),
          Expanded(child: body),
        ]),
      );
    });
  }
}
