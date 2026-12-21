import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../services/catalog_service.dart';
import 'console_screen.dart';
import 'setup_screen.dart';

/// Pick the consoles you own, then set them all up at once.
class ConsolesPage extends StatefulWidget {
  const ConsolesPage({super.key, required this.services});
  final AppServices services;

  @override
  State<ConsolesPage> createState() => _ConsolesPageState();
}

class _ConsolesPageState extends State<ConsolesPage> {
  final _selected = <String>{};
  AppServices get s => widget.services;

  Future<void> _refresh() async {
    try {
      await s.refreshCatalog();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Refresh failed: $e')));
      }
    }
    if (mounted) setState(() {});
  }

  void _toggle(Console c) => setState(() {
        if (!_selected.remove(c.id)) _selected.add(c.id);
      });

  Future<void> _openSetup() async {
    final chosen = s.catalog.consoles.where((c) => _selected.contains(c.id)).toList();
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SetupScreen(services: s, consoles: chosen),
    ));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final os = HostOs.current;
    final cat = s.catalog;
    final byMaker = <String, List<Console>>{};
    for (final c in cat.consoles) {
      byMaker.putIfAbsent(c.maker, () => []).add(c);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Consoles'),
        actions: [
          if (_selected.isNotEmpty)
            TextButton(onPressed: () => setState(_selected.clear), child: const Text('Clear')),
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Refresh catalog', onPressed: _refresh),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                'Select the consoles you own, then tap Set up. Tap a console for details.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
          if (s.loaded.origin != CatalogOrigin.remote)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Offline: using the ${s.loaded.origin == CatalogOrigin.cached ? 'last downloaded' : 'built-in'} '
                  'catalog from ${cat.updated}.',
                  style: TextStyle(color: Theme.of(context).colorScheme.tertiary),
                ),
              ),
            ),
          for (final entry in byMaker.entries) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              sliver: SliverToBoxAdapter(
                child: Text(entry.key, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 280,
                  mainAxisExtent: 104,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final c = entry.value[i];
                    final emus = cat.emulatorsFor(c, os);
                    return _ConsoleCard(
                      console: c,
                      emulators: emus,
                      selected: _selected.contains(c.id),
                      onToggle: emus.isEmpty ? null : () => _toggle(c),
                      onOpen: () async {
                        await Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => ConsoleScreen(services: s, console: c),
                        ));
                        if (mounted) setState(() {});
                      },
                    );
                  },
                  childCount: entry.value.length,
                ),
              ),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ]),
      ),
      floatingActionButton: _selected.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openSetup,
              icon: const Icon(Icons.download),
              label: Text('Set up ${_selected.length} console${_selected.length == 1 ? '' : 's'}'),
            ),
    );
  }
}

class _ConsoleCard extends StatelessWidget {
  const _ConsoleCard({
    required this.console,
    required this.emulators,
    required this.selected,
    required this.onToggle,
    required this.onOpen,
  });

  final Console console;
  final List<Emulator> emulators;
  final bool selected;
  final VoidCallback? onToggle;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = emulators.isNotEmpty;
    return Card(
      clipBehavior: Clip.antiAlias,
      color: selected ? theme.colorScheme.secondaryContainer : null,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 4, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(console.name,
                    style: theme.textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              Checkbox(value: selected, onChanged: onToggle == null ? null : (_) => onToggle!()),
            ]),
            Text(
              available
                  ? emulators.map((e) => e.name).join(' · ')
                  : 'Not available on ${HostOs.current.label}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: available ? null : theme.disabledColor,
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
