import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import 'cc_widgets.dart';
import 'romm_actions.dart';
import 'romm_widgets.dart';
import 'theme.dart';

enum ShellTab {
  home('Home', 'Home'),
  library('Library', 'Library'),
  pc('PC games', 'PC'),
  downloads('Downloads', 'Queue'),
  emulators('Emulators', 'Emulators'),
  profile('Profile', 'Profile');

  const ShellTab(this.label, this.mobileLabel);
  final String label;
  final String mobileLabel;

  /// Tabs shown on this device: PC games only on Windows.
  static List<ShellTab> get shown => [
        for (final t in values)
          if (t != pc || Platform.isWindows) t,
      ];
}

/// Desktop: page content keeps to the middle 70% of the window and stops
/// growing at 1920 px (a standard desktop). It never drops below 900 px (or the window, if smaller)
/// so the desktop layout stays in use. Children see the narrower width through
/// MediaQuery; backgrounds stay outside and fill the window.
class DesktopWidth extends StatelessWidget {
  const DesktopWidth({super.key, required this.child});
  final Widget child;

  static const max = 1920.0;
  static const share = 0.7;
  static const floor = 900.0;

  static double widthFor(double window) {
    final low = window < floor ? window : floor;
    return (window * share).clamp(low, max).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final w = widthFor(mq.size.width);
    if (w >= mq.size.width) return child;
    return Center(
      child: SizedBox(
        width: w,
        child: MediaQuery(data: mq.copyWith(size: Size(w, mq.size.height)), child: child),
      ),
    );
  }
}

/// The selected top-level tab. Pushed screens set it to jump back to a tab.
class ShellNav {
  static final tab = ValueNotifier<ShellTab>(ShellTab.home);

  /// Pops back to the shell and shows [t].
  static void go(BuildContext context, ShellTab t) {
    tab.value = t;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}

/// Desktop navigation: logo on the left, upper-case links on the right. The
/// active link is an accent block hanging from the top edge with a bolt.
class NavDesktop extends StatelessWidget {
  const NavDesktop({super.key, required this.active, required this.onTab, this.badge = 0, this.onSearch});
  final ShellTab? active;
  final ValueChanged<ShellTab> onTab;
  final int badge;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) => Container(
        height: 80,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Cc.bg.withValues(alpha: 0.92), Cc.bg.withValues(alpha: 0)],
          ),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(width: 40),
          SizedBox(
            height: 72,
            child: InkWell(onTap: () => onTab(ShellTab.home), child: const Center(child: CcLogo())),
          ),
          const Spacer(),
          if (onSearch != null)
            Padding(
              padding: const EdgeInsets.only(top: 18, right: 22),
              child: CcIconBox(Icons.search, onSearch, tooltip: 'Search all games'),
            ),
          for (final t in ShellTab.shown) t == active ? _active(t) : _link(t),
          const SizedBox(width: 32),
        ]),
      );

  Widget _active(ShellTab t) => Semantics(
        selected: true,
        button: true,
        child: Container(
          height: 74,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 15),
          decoration: BoxDecoration(color: Cc.accent, boxShadow: Cc.glow(0.55, 28)),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            Icon(Icons.bolt, size: 18, color: Cc.onAccent),
            const SizedBox(height: 7),
            Text(t.label.toUpperCase(), style: CcType.label(12, color: Cc.onAccent, spacing: 0.72)),
          ]),
        ),
      );

  Widget _link(ShellTab t) => InkWell(
        onTap: () => onTab(t),
        child: Container(
          height: 74,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 15),
          alignment: Alignment.bottomCenter,
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(t.label.toUpperCase(), style: CcType.label(12, color: Cc.fg, spacing: 0.72)),
            if (t == ShellTab.downloads && badge > 0) ...[const SizedBox(width: 6), CcTag('$badge', size: 9)],
          ]),
        ),
      );
}

/// Mobile navigation: equal tabs on a black bar; the active one rises as
/// an accent block with a bolt.
class NavMobile extends StatelessWidget {
  const NavMobile({super.key, required this.active, required this.onTab, this.badge = 0});
  final ShellTab active;
  final ValueChanged<ShellTab> onTab;
  final int badge;

  static const barHeight = 56.0;
  static const rise = 10.0;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return SizedBox(
      height: barHeight + rise + inset,
      child: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: barHeight + inset,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Cc.bg.withValues(alpha: 0.96),
              border: Border(top: BorderSide(color: Cc.fgA(0.16))),
            ),
          ),
        ),
        Positioned.fill(
          bottom: inset,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final t in ShellTab.shown) Expanded(child: t == active ? _active(t) : _link(t)),
          ]),
        ),
      ]),
    );
  }

  Widget _active(ShellTab t) => Semantics(
        selected: true,
        button: true,
        child: Container(
          height: barHeight + rise,
          decoration: BoxDecoration(color: Cc.accent, boxShadow: Cc.glow(0.55, 22)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.bolt, size: 15, color: Cc.onAccent),
            const SizedBox(height: 5),
            Text(t.mobileLabel.toUpperCase(), maxLines: 1, style: CcType.label(9.5, color: Cc.onAccent, spacing: 0.6)),
          ]),
        ),
      );

  Widget _link(ShellTab t) => SizedBox(
        height: barHeight,
        child: InkWell(
          onTap: () => onTab(t),
          child: Stack(children: [
            Center(
              child: Text(t.mobileLabel.toUpperCase(), maxLines: 1, style: CcType.label(9.5, color: Cc.dim, spacing: 0.6)),
            ),
            if (t == ShellTab.downloads && badge > 0) Positioned(top: 8, right: 6, child: CcTag('$badge', size: 8.5)),
          ]),
        ),
      );
}

/// Frame for screens pushed over the shell. Desktop keeps the navigation bar
/// on top and the « tab at the bottom-left; mobile has the « tab and an
/// optional main action along the bottom.
class PushedFrame extends StatelessWidget {
  const PushedFrame({super.key, required this.active, required this.child, this.action, this.background});
  final ShellTab? active;
  final Widget child;

  /// Mobile only: the main action beside the « tab (Download all missing, Sign in).
  final Widget? action;
  final Widget? background;

  /// Space to leave at the bottom of mobile content for the « tab and action.
  static const mobileBottom = 92.0;

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: Cc.bg,
      body: Stack(children: [
        Positioned.fill(child: background ?? const GridBackground()),
        if (wide)
          Positioned.fill(
            child: DesktopWidth(
              child: Stack(children: [
                Positioned.fill(child: child),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: ListenableBuilder(
                      listenable: context.downloads,
                      builder: (context, _) => NavDesktop(
                        active: active,
                        badge: context.downloads.activeCount,
                        onTab: (t) => ShellNav.go(context, t),
                        onSearch: () => openSearch(context),
                      ),
                    ),
                  ),
                ),
                if (canPop) const Positioned(left: 60, bottom: 0, child: BackTab(compact: true)),
              ]),
            ),
          )
        else
          Positioned.fill(child: child),
        if (!wide && (canPop || action != null))
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Cc.bg.withValues(alpha: 0), Cc.bg],
                  stops: const [0, 0.4],
                ),
              ),
              padding: EdgeInsets.fromLTRB(18, 24, 18, MediaQuery.paddingOf(context).bottom),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (canPop) const BackTab(),
                if (canPop && action != null) const SizedBox(width: 12),
                if (action != null) Expanded(child: Padding(padding: const EdgeInsets.only(bottom: 14), child: action!)),
              ]),
            ),
          ),
      ]),
    );
  }
}
