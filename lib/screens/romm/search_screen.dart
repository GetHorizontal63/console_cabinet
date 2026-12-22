import 'dart:async';

import 'package:flutter/material.dart';

import '../../romm/game_keys.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// Search across every supported console in the RomM library.
/// Ported from romm_to_esde_downloader's SearchScreen.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initial = ''});

  /// Search text to start with, e.g. a related game's name.
  final String initial;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<GameGroup> _results = const [];
  bool _loading = false;
  String? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initial.trim().length >= 2) {
      _q.text = widget.initial;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _search(widget.initial.trim(), ++_gen);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _debounce?.cancel();
    final gen = ++_gen;
    if (q.trim().length < 2) {
      setState(() {
        _results = const [];
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q.trim(), gen));
  }

  Future<void> _search(String q, int gen) async {
    final s = context.romm;
    final api = s.client;
    if (api == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final supported = {
      for (final c in s.consoles)
        for (final p in s.platformsFor(c)) p.id,
    };
    try {
      final page = await api.roms(search: q, limit: 120, orderBy: '');
      if (!mounted || gen != _gen) return;
      setState(() => _results = groupRoms(page.items.where((r) => supported.contains(r.platformId) && s.shown(r))));
    } catch (e) {
      if (mounted && gen == _gen) setState(() => _error = '$e');
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Widget _resultsSliver(bool wide, String q) {
    final bottom = wide ? 100.0 : PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom;
    if (_loading && _results.isEmpty) return const SliverToBoxAdapter(child: Loading(height: 200));
    if (q.length < 2) {
      return const SliverToBoxAdapter(
        child: EmptyState('Type at least two letters to search every console in your RomM library.', title: 'Search'),
      );
    }
    if (_results.isEmpty && !_loading) {
      return SliverToBoxAdapter(child: EmptyState('No games found for "$q".'));
    }
    return SliverPadding(
      padding: EdgeInsets.only(bottom: bottom),
      sliver: SliverGrid(
        gridDelegate: squareGrid(extent: wide ? 200 : 160, gap: wide ? 16 : 10),
        delegate: SliverChildBuilderDelegate(
          (context, i) => CoverCell(
            consoleId: context.romm.consoleForPlatform(_results[i].primary.platformId)?.id,
            child: GroupPoster(
              _results[i],
              platformKicker: true,
              consoleBadge: true,
              titleSize: wide ? 10.5 : 9.5,
              onTap: () => openGame(context, _results[i]),
            ),
          ),
          childCount: _results.length,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final wide = isWide(context);
      final q = _q.text.trim();
      final field = CcField(
        null,
        _q,
        hint: 'Search all games',
        autofocus: true,
        onChanged: _changed,
        action: TextInputAction.search,
        prefixIcon: Icons.search,
      );
      final count = q.length < 2 ? null : _loading ? 'Searching…' : '${_results.length} matches';
      final header = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PageTitle('Search', code: wide ? 'SRCH ALL ▾' : null, second: count, size: wide ? 50 : 30),
        SizedBox(height: wide ? 24 : 16),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: field),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: CcType.body(12, color: Cc.error)),
        ],
        SizedBox(height: wide ? 12 : 18),
      ]);
      if (wide) {
        return PushedFrame(
          active: null,
          child: DesktopPage(header: header, slivers: [_resultsSliver(wide, q)]),
        );
      }
      const pad = EdgeInsets.symmetric(horizontal: 18);
      return PushedFrame(
        active: null,
        child: CustomScrollView(slivers: [
          SliverPadding(
            padding: pad.copyWith(top: MediaQuery.paddingOf(context).top + 28),
            sliver: SliverToBoxAdapter(child: header),
          ),
          SliverPadding(padding: pad, sliver: _resultsSliver(wide, q)),
        ]),
      );
    });
  }
}
