import 'package:flutter/material.dart';

import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// Console grid with "Has games" and console-maker filters.
/// Ported from romm_to_esde_downloader's LibraryScreen.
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
      if (!s.connected) {
        return EmptyState('Connect to your RomM server to see your library.',
            icon: Icons.video_library_outlined, action: 'Connect to RomM', onAction: widget.onConnect);
      }
      final makers = ['All', ...{for (final c in s.consoles) c.maker}];
      final consoles = s.consoles
          .where((c) => s.store.console(c.id).enabled)
          .where((c) => _maker == 'All' || c.maker == _maker)
          .map((c) => (c, s.platformFor(c)))
          .where((e) => !_hasGamesOnly || (e.$2?.romCount ?? 0) > 0)
          .toList();
      final wide = isWide(context);

      return RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(physics: const AlwaysScrollableScrollPhysics(), slivers: [
          SliverSafeArea(
            bottom: false,
            sliver: SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Row(children: [
                  Expanded(
                    child: Text('My library',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.headlineMedium),
                  ),
                  if (s.refreshing)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(
                          dimension: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Xb.greenBright)),
                    )
                  else
                    IconButton(tooltip: 'Refresh library', icon: const Icon(Icons.refresh), onPressed: _refresh),
                  // The wide top bar has search already.
                  if (!wide)
                    IconButton(tooltip: 'Search', icon: const Icon(Icons.search), onPressed: () => openSearch(context)),
                ]),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(children: [
                FilterChip(
                  label: const Text('Has games'),
                  selected: _hasGamesOnly,
                  onSelected: (v) => setState(() => _hasGamesOnly = v),
                ),
                for (final m in makers) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(label: Text(m), selected: _maker == m, onSelected: (_) => setState(() => _maker = m)),
                ],
              ]),
            ),
          ),
          if (_refreshError != null)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Refresh failed: $_refreshError',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Xb.error)),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final (c, p) = consoles[i];
                  return ConsoleTile(c,
                      count: p?.romCount, available: p != null, onTap: () => openConsole(context, c));
                },
                childCount: consoles.length,
              ),
            ),
          ),
        ]),
      );
    });
  }
}
