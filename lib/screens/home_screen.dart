import 'dart:async';

import 'package:flutter/material.dart';

import '../app_services.dart';
import '../ui/romm_actions.dart';
import '../ui/romm_widgets.dart';
import '../ui/theme.dart';
import '../ui/update_prompt.dart';
import 'consoles_page.dart';
import 'romm/connect_screen.dart';
import 'romm/downloads_tab.dart';
import 'romm/home_tab.dart';
import 'romm/library_tab.dart';
import 'romm/profile_tab.dart';

enum _Tab {
  home('Home', Icons.home_outlined, Icons.home),
  library('Library', Icons.video_library_outlined, Icons.video_library),
  downloads('Downloads', Icons.download_outlined, Icons.download),
  emulators('Emulators', Icons.videogame_asset_outlined, Icons.videogame_asset),
  profile('Profile', Icons.person_outline, Icons.person);

  const _Tab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// App shell: a glass bottom bar on phones, a console-dashboard top bar on
/// wide screens. Ported from romm_to_esde_downloader's AppRoot.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.services});
  final AppServices services;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late _Tab _tab = widget.services.session.connected ? _Tab.home : _Tab.emulators;

  AppServices get s => widget.services;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startup());
  }

  Future<void> _startup() async {
    final ok = await s.startSession();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('RomM rejected the saved sign-in. Please sign in again.')));
      _connect();
    }
    // Watch for new app releases: now, every few hours, and on every return to
    // the app (quietly; failures are ignored; obeys the setting each time).
    s.updater.startWatching();
  }

  Future<void> _connect() async {
    final ok = await push<bool>(context, const ConnectScreen());
    if (ok == true && mounted) setState(() => _tab = _Tab.home);
  }

  void _select(_Tab t) => setState(() => _tab = t);

  @override
  Widget build(BuildContext context) {
    return UpdatePromptHost(
        updater: s.updater,
        child: Builder(builder: (context) {
          final wide = isWide(context);
          final pages = IndexedStack(index: _tab.index, children: [
            HomeTab(onProfile: () => _select(_Tab.profile), onConnect: _connect),
            LibraryTab(onConnect: _connect),
            const DownloadsTab(),
            ConsolesPage(services: s),
            ProfileTab(onConnect: _connect, onSignedOut: () => _select(_Tab.home)),
          ]);
          return ListenableBuilder(
            listenable: Listenable.merge([s.session, s.downloads]),
            builder: (context, _) {
              final active = s.downloads.activeCount;
              if (wide) {
                return Scaffold(
                  body: Column(children: [
                    _TopBar(tab: _tab, active: active, onTab: _select),
                    Expanded(
                      child: MediaQuery.removePadding(context: context, removeTop: true, child: pages),
                    ),
                  ]),
                );
              }
              return Scaffold(
                extendBody: true,
                body: pages,
                bottomNavigationBar: _BottomBar(tab: _tab, active: active, onTab: _select),
              );
            },
          );
        }),
    );
  }
}

Widget _tabIcon(_Tab t, Color color, int active, bool selected) {
  final icon = Icon(selected ? t.selectedIcon : t.icon, color: color);
  if (t != _Tab.downloads || active == 0) return icon;
  return Badge(
    backgroundColor: Xb.greenBright,
    textColor: Colors.black,
    label: Text('$active'),
    child: icon,
  );
}

/// Compact glass bar: grey items, white when selected.
class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.tab, required this.active, required this.onTab});
  final _Tab tab;
  final int active;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: glass(
        radius: const BorderRadius.vertical(top: Radius.circular(22)),
        strength: 1.2,
      ).copyWith(color: const Color(0xE6080B09)),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(children: [
            for (final t in _Tab.values)
              Expanded(
                child: InkResponse(
                  onTap: () => onTab(t),
                  radius: 40,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    _tabIcon(t, t == tab ? Colors.white : Xb.textFaint, active, t == tab),
                    const SizedBox(height: 2),
                    Text(t.label,
                        maxLines: 1,
                        style: Theme.of(context)
                            .textTheme
                            .labelSmall
                            ?.copyWith(color: t == tab ? Colors.white : Xb.textFaint)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Dashboard-style header for wide screens: avatar, text tabs, search, achievements, clock.
class _TopBar extends StatefulWidget {
  const _TopBar({required this.tab, required this.active, required this.onTab});
  final _Tab tab;
  final int active;
  final ValueChanged<_Tab> onTab;

  @override
  State<_TopBar> createState() => _TopBarState();
}

class _TopBarState extends State<_TopBar> {
  late final Timer _clock;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) => setState(() => _now = DateTime.now()));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final t = Theme.of(context).textTheme;
    final h = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    final clock = '$h:${_now.minute.toString().padLeft(2, '0')}';
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: glass(radius: BorderRadius.circular(22)),
          child: Row(children: [
            GestureDetector(
              onTap: () => widget.onTab(_Tab.profile),
              child: Avatar(s.user?.username ?? '?', s.avatarUrl(), size: 38),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final tab in _Tab.values)
                    InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () => widget.onTab(tab),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(children: [
                          Text(tab.label,
                              style: t.titleMedium
                                  ?.copyWith(color: tab == widget.tab ? Colors.white : Xb.textFaint)),
                          if (tab == _Tab.downloads && widget.active > 0) ...[
                            const SizedBox(width: 6),
                            Badge(
                              backgroundColor: Xb.greenBright,
                              textColor: Colors.black,
                              label: Text('${widget.active}'),
                            ),
                          ],
                        ]),
                      ),
                    ),
                ]),
              ),
            ),
            if (s.connected)
              IconButton(tooltip: 'Search', icon: const Icon(Icons.search), onPressed: () => openSearch(context)),
            if (s.connected)
              Text(achievementsLabel(s.user?.totalEarned ?? 0),
                  maxLines: 1, style: t.labelLarge?.copyWith(color: Xb.textDim)),
            const SizedBox(width: 18),
            Text(clock, style: t.titleMedium),
          ]),
        ),
      ),
    );
  }
}
