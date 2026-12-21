import 'dart:async';

import 'package:flutter/material.dart';

import '../../romm/game_keys.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// Search across every supported console in the RomM library.
/// Ported from romm_to_esde_downloader's SearchScreen.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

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
        if (s.platformFor(c) case final p?) p.id,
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

  @override
  Widget build(BuildContext context) {
    final q = _q.text.trim();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            controller: _q,
            autofocus: true,
            onChanged: _changed,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search all games',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Xb.outline)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: Xb.greenBright)),
            ),
          ),
        ),
      ),
      body: RommBuilder(builder: (context) {
        return Column(children: [
          if (_error != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(_error!, style: const TextStyle(color: Xb.error))),
          Expanded(
            child: _loading && _results.isEmpty
                ? const Loading()
                : q.length < 2
                    ? const EmptyState('Search across every console in your RomM library', icon: Icons.search)
                    : _results.isEmpty && !_loading
                        ? EmptyState('No games found for "$q"')
                        : GridView.builder(
                            padding: const EdgeInsets.all(16),
                            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 130,
                              childAspectRatio: 3 / 4,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                            itemCount: _results.length,
                            itemBuilder: (context, i) =>
                                GroupTile(_results[i], onTap: () => openGame(context, _results[i])),
                          ),
          ),
        ]);
      }),
    );
  }
}
