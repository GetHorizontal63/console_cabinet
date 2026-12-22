import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../romm/game_keys.dart';
import '../romm/rom_download_queue.dart';
import '../romm/romm_models.dart';
import '../romm/romm_session.dart';
import '../romm/romm_store.dart';
import 'cc_widgets.dart';
import 'pad_navigator.dart';
import 'romm_actions.dart';
import 'svg_css.dart';
import 'theme.dart';

/// Gives every widget below it access to the app's services.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});
  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  static AppServices? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()?.services;

  @override
  bool updateShouldNotify(AppScope old) => old.services != services;
}

extension AppContext on BuildContext {
  AppServices get services => AppScope.of(this);
  RommSession get romm => AppScope.of(this).session;
  RomDownloadQueue get downloads => AppScope.of(this).downloads;
}

/// Desktop layout: a window or tablet wide enough for the side-by-side designs.
/// Phones, in either orientation, get the mobile layouts.
bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 840;

/// Rebuilds when the RomM session or the download queue changes.
class RommBuilder extends StatelessWidget {
  const RommBuilder({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([context.romm, context.downloads]),
        builder: (context, _) => builder(context),
      );
}

String achievementsLabel(int n) => n == 1 ? '1 achievement' : '$n achievements';

/// "USA · 2001", "Europe", "3 versions": the kicker line on a game card.
String posterKicker(GameGroup g, {bool platform = false}) {
  final r = g.primary;
  final parts = <String>[
    if (platform) r.platformName else if (r.regions.isNotEmpty) r.regions.first,
    if (g.versions.length > 1) '${g.versions.length} versions' else if (r.releaseYear != null) '${r.releaseYear}',
  ];
  return parts.join(' · ');
}

/// A short, readable name for one version of a game: its tags from the file
/// name ("USA · Rev 1"), else its regions, else the file name.
String versionLabel(Rom v) {
  final tags = RegExp(r'\(([^)]*)\)').allMatches(v.fsNameNoExt).map((m) => m.group(1)!.trim()).where((t) => t.isNotEmpty);
  if (tags.isNotEmpty) return tags.join(' · ');
  if (v.regions.isNotEmpty) return v.regions.join(' / ');
  return v.fsNameNoExt;
}

// ---------------------------------------------------------------------- images

/// An image from the RomM server or a cover host, loaded through the session's
/// cache (same certificate rules and auth as the API). SVGs are supported.
class RommImage extends StatefulWidget {
  const RommImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.placeholder,
    this.error,
    this.grayscale = false,
    this.onError,
  });

  final String? url;
  final BoxFit fit;
  final Alignment alignment;
  final Widget? placeholder;
  final Widget? error;
  final bool grayscale;
  final VoidCallback? onError;

  /// Files already resolved this run, so rebuilt tiles show art without a flash.
  static final _resolved = <String, File>{};
  static final _failed = <String>{};

  @override
  State<RommImage> createState() => _RommImageState();
}

class _RommImageState extends State<RommImage> {
  File? _file;
  String? _svg;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(RommImage old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _load();
  }

  bool get _isSvg => (widget.url ?? '').toLowerCase().split('?').first.endsWith('.svg');

  Future<void> _load() async {
    final url = widget.url;
    _svg = null;
    _failed = false;
    _file = url == null ? null : RommImage._resolved[url];
    if (url == null || RommImage._failed.contains(url)) {
      _fail();
      return;
    }
    try {
      final f = _file ?? await context.romm.imageFile(url);
      String? svg;
      if (_isSvg) {
        // RomM's platform art colours its shapes with CSS classes, which
        // flutter_svg ignores (everything would paint black): inline them.
        svg = inlineSvgCss(await f.readAsString());
        // Validate before painting so a broken SVG falls back like a broken bitmap.
        await vg.loadPicture(SvgStringLoader(svg), null);
      }
      RommImage._resolved[url] = f;
      if (!mounted || widget.url != url) return;
      setState(() {
        _file = f;
        _svg = svg;
      });
    } catch (_) {
      RommImage._failed.add(url);
      if (mounted && widget.url == url) _fail();
    }
  }

  void _fail() {
    if (_failed) return;
    _failed = true;
    if (mounted) setState(() {});
    widget.onError?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.error ?? widget.placeholder ?? const SizedBox.shrink();
    final f = _file;
    if (f == null || (_isSvg && _svg == null)) return widget.placeholder ?? const SizedBox.shrink();
    Widget img = _isSvg
        ? SvgPicture.string(_svg!, fit: widget.fit, alignment: widget.alignment)
        : Image.file(
            f,
            fit: widget.fit,
            alignment: widget.alignment,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                RommImage._failed.add(widget.url!);
                _fail();
              });
              return widget.error ?? widget.placeholder ?? const SizedBox.shrink();
            },
          );
    if (widget.grayscale) img = Dimmed(brightness: 1, child: img);
    return img;
  }
}

/// Box art, or a dark accent-tinted placeholder with the title when there is none.
class CoverArt extends StatelessWidget {
  const CoverArt(this.url, {super.key, this.title = '', this.grey = false, this.alignment = Alignment.center});
  final String? url;
  final String title;
  final bool grey;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(const Color(0xFF2A2A30), Cc.accent, 0.22)!, const Color(0xFF0B0B0D)],
        ),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(10),
      child: title.isEmpty
          ? null
          : TrackedText(title.toUpperCase(),
              maxLines: 4,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: CcType.label(10, color: const Color(0xFFA2A2A8))),
    );
    if (url == null) return placeholder;
    return RommImage(
      url,
      grayscale: grey,
      alignment: alignment,
      placeholder: Container(color: const Color(0xFF18181B)),
      error: placeholder,
    );
  }
}

/// RomM's own platform artwork, with the fallbacks RomM's web UI uses.
class ConsoleIcon extends StatefulWidget {
  const ConsoleIcon(this.console, {super.key, this.size});
  final Console console;
  final double? size;

  @override
  State<ConsoleIcon> createState() => _ConsoleIconState();
}

class _ConsoleIconState extends State<ConsoleIcon> {
  int _idx = 0;
  List<String> _urls = const [];

  @override
  Widget build(BuildContext context) {
    final urls = context.romm.platformIconUrls(widget.console);
    if (urls.join('|') != _urls.join('|')) {
      _urls = urls;
      _idx = 0;
    }
    // Skip URLs already known to fail.
    while (_idx < _urls.length && RommImage._failed.contains(_urls[_idx])) {
      _idx++;
    }
    final Widget child = _idx >= _urls.length
        ? Icon(Icons.sports_esports_outlined, color: Cc.fg, size: widget.size)
        : RommImage(
            _urls[_idx],
            key: ValueKey(_urls[_idx]),
            fit: BoxFit.contain,
            onError: () => WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _idx++);
            }),
          );
    return SizedBox.square(dimension: widget.size, child: child);
  }
}

/// A blurred copy of [url] filling its parent: hero backdrops.
class BlurredArt extends StatelessWidget {
  const BlurredArt(this.url, {super.key, this.sigma = 30, this.opacity = 0.6, this.grey = false});
  final String? url;
  final double sigma;
  final double opacity;
  final bool grey;

  @override
  Widget build(BuildContext context) {
    if (url == null) return const SizedBox.shrink();
    return Opacity(
      opacity: opacity,
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
        child: RommImage(url, fit: BoxFit.cover, grayscale: grey),
      ),
    );
  }
}

// ---------------------------------------------------------------------- tags & bits

/// ON DEVICE, ON PS2 +1, or nothing.
Widget? ownershipTag(BuildContext context, Ownership own, {double size = 8.5}) {
  if (own.here) return CcTag('On device', size: size);
  if (own.elsewhere.isNotEmpty) {
    final first = context.romm.consoleById(own.elsewhere.first)?.shortName ?? own.elsewhere.first;
    final more = own.elsewhere.length > 1 ? ' +${own.elsewhere.length - 1}' : '';
    return CcTag('On $first$more', size: size, muted: true);
  }
  return null;
}

/// The RomM avatar, or the user's initial in the accent colour.
class Avatar extends StatelessWidget {
  const Avatar(this.name, this.url, {super.key, this.size = 40});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = Center(
      child: TrackedText(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
          style: CcType.display(size * 0.5, color: Cc.accent)),
    );
    return SizedBox.square(
      dimension: size,
      child: url == null ? letter : ClipRect(child: RommImage(url, placeholder: letter, error: letter)),
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key, this.height});
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: Center(
          child: SizedBox(width: 160, child: TrackLine(null, height: 4)),
        ),
      );
}

/// A centred message under a target dot, with an optional action.
class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.title, this.action, this.onAction});
  final String text;
  final String? title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const TargetDot(size: 16),
              if (title != null) ...[
                const SizedBox(height: 16),
                TrackedText(title!.toUpperCase(), textAlign: TextAlign.center, style: CcType.display(22)),
              ],
              const SizedBox(height: 14),
              Text(text, textAlign: TextAlign.center, style: CcType.body(13)),
              if (action != null && onAction != null) ...[
                const SizedBox(height: 20),
                CcButton(action!, onAction, kind: CcButtonKind.accent),
              ],
            ]),
          ),
        ),
      );
}

/// One settings block: ring-dot heading, then a panel with a title, a line of
/// detail and a control. With [onTap] the whole panel is a button.
class SettingBlock extends StatelessWidget {
  const SettingBlock({
    super.key,
    this.header,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.child,
    this.subtitleColor,
  });

  final String? header;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Extra content under the title row (fields, swatches).
  final Widget? child;
  final Color? subtitleColor;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (header != null) ...[BlockHeader(header!), const SizedBox(height: 12)],
        Plate(
          onTap: onTap,
          padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 34),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    TrackedText(title.toUpperCase(), style: CcType.label(11.5, color: Cc.fg)),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(subtitle!, style: CcType.body(11, color: subtitleColor ?? Cc.dim)),
                    ],
                  ]),
                ),
                if (trailing != null) ...[const SizedBox(width: 14), trailing!],
              ]),
            ),
            if (child != null) ...[const SizedBox(height: 12), child!],
          ]),
        ),
      ]);
}

// ---------------------------------------------------------------------- tiles

/// The first active download among a group's versions.
RomJob? activeJob(RomDownloadQueue q, List<int> ids) {
  for (final id in ids) {
    final j = q.activeFor(id);
    if (j != null) return j;
  }
  return null;
}

/// Game card: box art behind a fade, centred kicker and title, an ON DEVICE
/// tag and a download line. Lights up with the accent on hover or focus.
class Poster extends StatefulWidget {
  const Poster({
    super.key,
    required this.title,
    required this.onTap,
    this.kicker,
    this.coverUrl,
    this.tag,
    this.job,
    this.titleSize = 11,
    this.art,
    this.onSecondary,
    this.badge,
  });

  /// Top-right corner: which console the game is for ([ConsoleBadge]).
  final Widget? badge;

  /// Long press or right-click (e.g. game details when a tap plays).
  final VoidCallback? onSecondary;

  /// Replaces the RomM cover (PC games load their own art).
  final Widget? art;
  final String title;
  final VoidCallback onTap;
  final String? kicker;
  final String? coverUrl;
  final Widget? tag;
  final RomJob? job;
  final double titleSize;

  @override
  State<Poster> createState() => _PosterState();
}

class _PosterState extends State<Poster> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.titleSize;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        border: Border.all(color: _lit ? Cc.accent : Cc.lineFaint),
        boxShadow: _lit ? Cc.glow(0.45, 22) : null,
      ),
      child: ClipRect(
        child: Material(
          type: MaterialType.transparency,
          child: Actions(
            // X on a controller: the second action (the game's page).
            actions: {
              PadSecondaryIntent: CallbackAction<PadSecondaryIntent>(onInvoke: (_) {
                widget.onSecondary?.call();
                return null;
              }),
            },
            child: InkWell(
            onTap: widget.onTap,
            onLongPress: widget.onSecondary,
            onSecondaryTap: widget.onSecondary,
            onHover: (v) => setState(() => _lit = v),
            onFocusChange: (v) => setState(() => _lit = v),
            child: Stack(fit: StackFit.expand, children: [
              widget.art ?? CoverArt(widget.coverUrl),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.42, 1],
                    colors: [Color(0x00000000), Color(0xE6000000)],
                  ),
                ),
              ),
              if (widget.tag != null) Positioned(left: 0, top: 0, child: widget.tag!),
              if (widget.badge != null) Positioned(right: 0, top: 0, child: widget.badge!),
              Positioned(
                left: 6,
                right: 6,
                bottom: s * 0.9,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (widget.kicker != null && widget.kicker!.isNotEmpty) ...[
                    TrackedText(widget.kicker!.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: CcType.kicker(s * 0.66, color: const Color(0xFFB8B8BE))),
                    SizedBox(height: s * 0.3),
                  ],
                  TrackedText(widget.title.toUpperCase(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: CcType.label(s, color: Colors.white)),
                  if (widget.job != null) ...[
                    const SizedBox(height: 5),
                    TrackLine(widget.job!.progress, height: 6, base: const Color(0x40FFFFFF)),
                  ],
                ]),
              ),
            ]),
          ),
          ),
        ),
      ),
    );
  }
}

/// A [Poster] for a group of versions, wired to the session and the download queue.
/// A game on this device plays on tap, like ES-DE; long press or right-click
/// opens its page. [onTap] is what opens the page.
class GroupPoster extends StatelessWidget {
  const GroupPoster(this.group,
      {super.key, this.consoleId, this.titleSize = 11, this.platformKicker = false, this.onTap, this.consoleBadge = false});
  final GameGroup group;
  final String? consoleId;
  final double titleSize;

  /// Show the platform in the kicker (search results, mixed rows).
  final bool platformKicker;
  final VoidCallback? onTap;

  /// Show the console in the top-right corner.
  final bool consoleBadge;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = group.primary;
    final console = consoleId != null ? s.consoleById(consoleId!) : s.consoleForPlatform(rom.platformId);
    final own = s.ownership(group.versions, console?.id);
    final details = onTap ?? () => openGame(context, group);
    final playId = (own.exact || own.here) ? console?.id : null;
    return Poster(
      title: rom.name,
      kicker: posterKicker(group, platform: platformKicker),
      coverUrl: s.coverFor(rom),
      tag: ownershipTag(context, own, size: titleSize * 0.76),
      job: activeJob(context.downloads, group.ids),
      titleSize: titleSize,
      onTap: playId != null ? () => playGroup(context, group, playId) : details,
      onSecondary: playId != null ? details : null,
      badge: consoleBadge && console != null ? ConsoleBadge(console, size: titleSize) : null,
    );
  }
}

/// A controller icon and the console's short name, for a poster's corner.
class ConsoleBadge extends StatelessWidget {
  const ConsoleBadge(this.console, {super.key, this.size = 11});
  final Console console;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: console.name,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: size * 0.45, vertical: size * 0.3),
          color: const Color(0xD90B0B0D),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.sports_esports, size: size * 1.25, color: Cc.accent),
            SizedBox(width: size * 0.35),
            TrackedText(console.shortName.toUpperCase(), style: CcType.label(size * 0.72, color: Colors.white)),
          ]),
        ),
      );
}

/// A square grid cell holding a cover in its console's shape (Console
/// settings → Box art), centred, so mixed shapes still line up in a grid.
class CoverCell extends StatelessWidget {
  const CoverCell({super.key, required this.consoleId, required this.child});
  final String? consoleId;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shape = consoleId == null ? CoverShape.portrait : context.romm.store.console(consoleId!).coverShape;
    return Center(child: AspectRatio(aspectRatio: shape.ratio, child: child));
  }
}

/// Grid layout for [CoverCell]s: square cells about [extent] wide.
SliverGridDelegate squareGrid({required double extent, required double gap}) =>
    SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: extent,
      childAspectRatio: 1,
      crossAxisSpacing: gap,
      mainAxisSpacing: gap,
    );

/// Console card: platform art, maker, short name and game count. Lights up
/// with the accent on hover or focus.
class ConsoleCard extends StatefulWidget {
  const ConsoleCard(this.console, {super.key, required this.count, required this.available, required this.onTap, this.compact = false});
  final Console console;
  final int? count;
  final bool available;
  final VoidCallback onTap;
  final bool compact;

  @override
  State<ConsoleCard> createState() => _ConsoleCardState();
}

class _ConsoleCardState extends State<ConsoleCard> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.console;
    final m = widget.compact;
    final count = !widget.available
        ? 'Not on server'
        : widget.count == null
            ? ''
            : widget.count == 1
                ? '1 game'
                : '${widget.count} games';
    final sub = _lit ? Cc.onAccent : Cc.dim;
    return Opacity(
      opacity: widget.available ? 1 : 0.4,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          color: _lit ? Cc.accent : Cc.panel,
          border: Border.all(color: _lit ? Cc.accent : Cc.lineFaint),
          boxShadow: _lit ? Cc.glow(0.5, 30) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onHover: (v) => setState(() => _lit = v),
            onFocusChange: (v) => setState(() => _lit = v),
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, m ? 18 : 30, 8, m ? 10 : 14),
              child: Column(children: [
                Expanded(child: Center(child: FractionallySizedBox(widthFactor: 0.62, child: ConsoleIcon(c)))),
                SizedBox(height: m ? 6 : 10),
                if (!m)
                  TrackedText(c.maker.toUpperCase(),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.kicker(7.5, color: sub)),
                if (!m) const SizedBox(height: 5),
                TrackedText(c.shortName.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: CcType.display(m ? 13 : 16, color: _lit ? Cc.onAccent : Cc.fg)),
                const SizedBox(height: 4),
                Text(count, maxLines: 1, style: CcType.body(m ? 9.5 : 10, color: sub)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
