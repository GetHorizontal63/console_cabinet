import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import 'cc_widgets.dart';
import 'romm_actions.dart';
import 'romm_widgets.dart';
import 'theme.dart';

enum ShellTab {
  home('Home', 'Home'),
  library('Library', 'Library'),
  consoles('Consoles', 'Consoles'),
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
        child: DesktopBleed(
          bleed: (mq.size.width - w) / 2,
          child: MediaQuery(data: mq.copyWith(size: Size(w, mq.size.height)), child: child),
        ),
      ),
    );
  }
}

/// Desktop page frame. The header (title and controls) stays pinned under the
/// nav, anchored to the content's left edge; only [slivers] scroll, fading in
/// under the header instead of being cut off.
class DesktopPage extends StatelessWidget {
  const DesktopPage({
    super.key,
    required this.header,
    required this.slivers,
    this.onRefresh,
    this.controller,
    this.bottom = 100,
  });

  final Widget header;
  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;
  final ScrollController? controller;
  final double bottom;

  /// Space below the nav before the header starts.
  static const top = 108.0;

  /// Left and right margin of desktop pages: titles and content share it.
  static double sideOf(BuildContext context) =>
      (MediaQuery.sizeOf(context).width * 0.035).clamp(24.0, 56.0).toDouble();

  @override
  Widget build(BuildContext context) {
    final side = sideOf(context);
    Widget scroll = CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
        for (final s in slivers) SliverPadding(padding: EdgeInsets.symmetric(horizontal: side), sliver: s),
        SliverToBoxAdapter(child: SizedBox(height: bottom)),
      ],
    );
    scroll = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Color(0x00000000), Color(0xFF000000)],
        stops: [0, r.height <= 0 ? 0 : (24 / r.height).clamp(0.0, 1.0).toDouble()],
      ).createShader(r),
      child: scroll,
    );
    final refresh = onRefresh;
    if (refresh != null) {
      scroll = RefreshIndicator(onRefresh: refresh, color: Cc.accent, backgroundColor: Cc.ink, child: scroll);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: EdgeInsets.fromLTRB(side, top, side, 12), child: header),
      Expanded(child: scroll),
    ]);
  }
}

/// How far the window extends past the content column on each side.
class DesktopBleed extends InheritedWidget {
  const DesktopBleed({super.key, required this.bleed, required super.child});
  final double bleed;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopBleed>()?.bleed ?? 0;

  @override
  bool updateShouldNotify(DesktopBleed old) => old.bleed != bleed;
}

/// A background that runs past the content column into the side gutters and
/// fades out there, starting at the column's edge, instead of stopping hard.
/// Use it for art and washes only; the column's content stays inside.
class BleedFade extends StatelessWidget {
  const BleedFade({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bleed = DesktopBleed.of(context);
    if (bleed <= 0) return child;
    return LayoutBuilder(builder: (context, box) {
      final total = box.maxWidth + bleed * 2;
      final edge = bleed / total;
      // Eased fall-off so the art dissolves rather than ending in a visible ramp.
      const ease = [1.0, 0.82, 0.55, 0.3, 0.12, 0.0];
      final stops = <double>[];
      final alphas = <double>[];
      for (var i = ease.length - 1; i >= 0; i--) {
        stops.add(edge * (1 - i / (ease.length - 1)));
        alphas.add(ease[i]);
      }
      final left = List.generate(stops.length, (i) => (stops[i], alphas[i]));
      final all = [
        ...left,
        for (final e in left.reversed) (1 - e.$1, e.$2),
      ];
      return OverflowBox(
        minWidth: total,
        maxWidth: total,
        alignment: Alignment.center,
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (r) => LinearGradient(
            colors: [for (final e in all) Color.fromRGBO(0, 0, 0, e.$2)],
            stops: [for (final e in all) e.$1],
          ).createShader(r),
          child: child,
        ),
      );
    });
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
  const NavDesktop({super.key, required this.active, required this.onTab, this.badge = 0, this.onSearch, this.onBack});
  final ShellTab? active;
  final ValueChanged<ShellTab> onTab;
  final int badge;
  final VoidCallback? onSearch;

  /// Pushed screens: a Back button in the top-left corner, before the logo.
  final VoidCallback? onBack;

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
          SizedBox(width: onBack == null ? 40 : 24),
          if (onBack != null)
            Padding(
              padding: const EdgeInsets.only(top: 16, right: 22),
              child: Tooltip(
                message: 'Back to the previous page',
                child: CcButton('Back', onBack,
                    icon: Icons.keyboard_double_arrow_left, kind: CcButtonKind.accent, height: 40, fontSize: 11),
              ),
            ),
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
            TrackedText(t.label.toUpperCase(), style: CcType.label(12, color: Cc.onAccent, spacing: 0.72)),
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
            TrackedText(t.label.toUpperCase(), style: CcType.label(12, color: Cc.fg, spacing: 0.72)),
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
            TrackedText(t.mobileLabel.toUpperCase(), maxLines: 1, style: CcType.label(9.5, color: Cc.onAccent, spacing: 0.6)),
          ]),
        ),
      );

  Widget _link(ShellTab t) => SizedBox(
        height: barHeight,
        child: InkWell(
          onTap: () => onTab(t),
          child: Stack(children: [
            Center(
              child: TrackedText(t.mobileLabel.toUpperCase(), maxLines: 1, style: CcType.label(9.5, color: Cc.dim, spacing: 0.6)),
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
              child: Stack(clipBehavior: Clip.none, children: [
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
                        onBack: canPop ? () => Navigator.of(context).maybePop() : null,
                      ),
                    ),
                  ),
                ),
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
