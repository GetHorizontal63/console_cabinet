import 'package:flutter/material.dart';

import '../app_services.dart';
import '../ui/pad_navigator.dart';
import '../ui/romm_actions.dart';
import '../ui/romm_widgets.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../ui/update_prompt.dart';
import '../services/pc_library.dart';
import 'consoles_page.dart';
import 'pc_games_tab.dart';
import 'romm/connect_screen.dart';
import 'romm/consoles_tab.dart';
import 'romm/downloads_tab.dart';
import 'romm/home_tab.dart';
import 'romm/library_tab.dart';
import 'romm/profile_tab.dart';

/// App shell. Desktop: pages run full-bleed under the navigation bar.
/// Mobile: pages above the tab bar at the bottom.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.services});
  final AppServices services;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  AppServices get s => widget.services;

  @override
  void initState() {
    super.initState();
    ShellNav.tab.value = s.session.connected ? ShellTab.home : ShellTab.emulators;
    ShellNav.tab.addListener(_tabChanged);
    PadNavigator.onShoulder = _shoulder;
    PadNavigator.onStart = _padSearch;
    WidgetsBinding.instance.addPostFrameCallback((_) => _startup());
  }

  @override
  void dispose() {
    if (PadNavigator.onShoulder == _shoulder) PadNavigator.onShoulder = null;
    if (PadNavigator.onStart == _padSearch) PadNavigator.onStart = null;
    ShellNav.tab.removeListener(_tabChanged);
    super.dispose();
  }

  void _tabChanged() {
    if (mounted) setState(() {});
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
    if (ok == true && mounted) _select(ShellTab.home);
  }

  void _select(ShellTab t) => ShellNav.tab.value = t;

  /// The main screen is showing, not a page pushed over it.
  bool get _onTop => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  /// LB / RB on a controller: previous / next tab, wrapping round.
  void _shoulder(int step) {
    if (!_onTop) return;
    final tabs = [
      for (final t in ShellTab.values)
        if (t != ShellTab.pc || PcLibrary.supported) t,
    ];
    final i = tabs.indexOf(ShellNav.tab.value);
    _select(tabs[((i < 0 ? 0 : i) + step) % tabs.length]);
  }

  /// Start on a controller: search, when there's a library to search.
  void _padSearch() {
    if (_onTop && s.session.connected) openSearch(context);
  }

  @override
  Widget build(BuildContext context) {
    final tab = ShellNav.tab.value;
    return UpdatePromptHost(
      updater: s.updater,
      child: Builder(builder: (context) {
        final wide = isWide(context);
        final pages = IndexedStack(index: tab.index, clipBehavior: Clip.none, children: [
          for (final (i, page) in [
            HomeTab(onConnect: _connect),
            LibraryTab(onConnect: _connect),
            ConsolesTab(onConnect: _connect),
            PcLibrary.supported ? const PcGamesTab() : const SizedBox.shrink(),
            const DownloadsTab(),
            ConsolesPage(services: s),
            ProfileTab(onConnect: _connect, onSignedOut: () => _select(ShellTab.home)),
          ].indexed)
            // Controller focus only moves within the tab that's showing.
            ExcludeFocus(excluding: i != tab.index, child: page),
        ]);
        return ListenableBuilder(
          listenable: s.downloads,
          builder: (context, _) {
            final active = s.downloads.activeCount;
            if (wide) {
              return Scaffold(
                backgroundColor: Cc.bg,
                body: Stack(children: [
                  const Positioned.fill(child: GridBackground()),
                  Positioned.fill(
                    child: DesktopWidth(
                      child: Stack(clipBehavior: Clip.none, children: [
                        Positioned.fill(child: pages),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: SafeArea(
                            bottom: false,
                            child: NavDesktop(
                              active: tab,
                              badge: active,
                              onTab: _select,
                              onSearch: s.session.connected ? () => openSearch(context) : null,
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ]),
              );
            }
            return Scaffold(
              backgroundColor: Cc.bg,
              extendBody: true,
              body: Stack(children: [
                const Positioned.fill(child: GridBackground(center: Alignment(0.6, -0.9))),
                Positioned.fill(child: pages),
              ]),
              bottomNavigationBar: NavMobile(active: tab, badge: active, onTab: _select),
            );
          },
        );
      }),
    );
  }
}
