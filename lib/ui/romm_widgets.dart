import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../romm/game_keys.dart';
import '../romm/rom_download_queue.dart';
import '../romm/romm_session.dart';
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

/// Landscape or a big window: console-dashboard layout.
bool isWide(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.width >= 900 || (s.width > s.height && s.width >= 560);
}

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

Color accentFor(Console? c) => GamePalette.forMaker(c?.maker).primary;

String achievementsLabel(int n) => n == 1 ? '1 achievement' : '$n achievements';

// ---------------------------------------------------------------------- images

/// An image from the RomM server or a cover host, loaded through the session's
/// cache (same certificate rules and auth as the API). SVGs are supported.
class RommImage extends StatefulWidget {
  const RommImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.error,
    this.grayscale = false,
    this.onError,
  });

  final String? url;
  final BoxFit fit;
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
        svg = await f.readAsString();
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
        ? SvgPicture.string(_svg!, fit: widget.fit)
        : Image.file(
            f,
            fit: widget.fit,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                RommImage._failed.add(widget.url!);
                _fail();
              });
              return widget.error ?? widget.placeholder ?? const SizedBox.shrink();
            },
          );
    if (widget.grayscale) {
      img = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: img,
      );
    }
    return img;
  }
}

/// Box art with a gradient placeholder showing the title when there is no cover.
class Cover extends StatelessWidget {
  const Cover(this.url, this.title, this.accent, {super.key});
  final String? url;
  final String title;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [accent.withValues(alpha: 0.85), Xb.surfaceHi],
        ),
      ),
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.all(8),
      child: Text(title,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Colors.white)),
    );
    if (url == null) return placeholder;
    return RommImage(
      url,
      placeholder: Container(color: Xb.surfaceHi),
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
        ? Icon(Icons.sports_esports, color: Xb.textDim, size: widget.size)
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

// ---------------------------------------------------------------------- tags & bits

/// Small uppercase tag on a frosted chip.
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key, this.color = Colors.black});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
        ),
        child: Text(text,
            maxLines: 1,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white, letterSpacing: 0.6)),
      );
}

/// "ON PS2 +1": the same title is already on the device for another console.
class OwnedElsewhereBadge extends StatelessWidget {
  const OwnedElsewhereBadge(this.consoleIds, {super.key});
  final List<String> consoleIds;

  @override
  Widget build(BuildContext context) {
    final first = context.romm.consoleById(consoleIds.first)?.shortName ?? consoleIds.first;
    return StatusTag('ON ${first.toUpperCase()}${consoleIds.length > 1 ? ' +${consoleIds.length - 1}' : ''}');
  }
}

/// ON DEVICE, ON PS2 +1, or nothing.
Widget? ownershipTag(Ownership own, {Color color = Xb.green}) {
  if (own.here) return StatusTag('ON DEVICE', color: color);
  if (own.elsewhere.isNotEmpty) return OwnedElsewhereBadge(own.elsewhere);
  return null;
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = Xb.surfaceTop, this.textColor = Xb.text});
  final String text;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(50)),
        child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: textColor)),
      );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, this.url, {super.key, this.size = 40});
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letter = Center(
      child: Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: size * 0.42)),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Xb.green,
        border: Border.all(color: Xb.greenGlow.withValues(alpha: 0.6), width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: url == null ? letter : RommImage(url, placeholder: letter, error: letter),
    );
  }
}

class Loading extends StatelessWidget {
  const Loading({super.key, this.height});
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: const Center(child: CircularProgressIndicator(color: Xb.greenBright)),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.sports_esports, this.action, this.onAction});
  final String text;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Xb.textFaint),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Xb.textDim)),
            if (action != null && onAction != null) ...[
              const SizedBox(height: 16),
              XbButton(action!, onAction),
            ],
          ]),
        ),
      );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.leading});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 8, 8),
        child: Row(children: [
          if (leading != null) ...[SizedBox.square(dimension: 28, child: leading), const SizedBox(width: 10)],
          Expanded(
            child: Text(title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleLarge),
          ),
          if (action != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// Glossy accent button.
class XbButton extends StatelessWidget {
  const XbButton(this.text, this.onPressed,
      {super.key, this.icon, this.color = Xb.green, this.contentColor = Colors.white, this.expand = false});
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color color;
  final Color contentColor;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final btn = Container(
      height: 50,
      decoration: BoxDecoration(
        borderRadius: tileRadius,
        gradient: enabled
            ? LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withValues(alpha: 0.95), color.withValues(alpha: 0.7)],
              )
            : null,
        color: enabled ? null : Xb.surfaceTop,
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: tileRadius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: enabled ? contentColor : Xb.textFaint),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: enabled ? contentColor : Xb.textFaint)),
              ),
            ]),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

class XbSecondaryButton extends StatelessWidget {
  const XbSecondaryButton(this.text, this.onPressed, {super.key, this.icon, this.expand = false});
  final String text;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final fg = enabled ? Xb.text : Xb.textFaint;
    final btn = Container(
      height: 50,
      decoration: glass(radius: tileRadius),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: tileRadius,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (icon != null) ...[Icon(icon, size: 20, color: fg), const SizedBox(width: 8)],
              Flexible(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w600, color: fg)),
              ),
            ]),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

/// Thin progress bar: determinate when [value] is known.
class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, this.color = Xb.greenGlow});
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
        value: value,
        color: color,
        backgroundColor: Colors.white.withValues(alpha: 0.2),
        minHeight: 4,
        borderRadius: BorderRadius.circular(2),
      );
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

class GameTile extends StatelessWidget {
  const GameTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
    required this.accent,
    required this.own,
    required this.job,
    required this.onTap,
    this.width,
  });

  final String title;
  final String? subtitle;
  final String? coverUrl;
  final Color accent;
  final Ownership own;
  final RomJob? job;
  final VoidCallback onTap;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final tag = ownershipTag(own);
    final t = Theme.of(context).textTheme;
    final tile = AspectRatio(
      aspectRatio: 3 / 4,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: tileRadius,
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            child: Stack(fit: StackFit.expand, children: [
              Cover(coverUrl, '', accent),
              // Title and details sit on the art, over a fade to black.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.45, 1],
                    colors: [Colors.transparent, Color(0xE6000000)],
                  ),
                ),
              ),
              if (tag != null) Positioned(left: 6, top: 6, child: tag),
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.labelLarge?.copyWith(color: Colors.white)),
                  if (subtitle != null)
                    Text(subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelSmall?.copyWith(color: Colors.white.withValues(alpha: 0.75))),
                  if (job != null) ...[const SizedBox(height: 5), ProgressBar(job!.progress)],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
    return width == null ? tile : SizedBox(width: width, child: tile);
  }
}

/// A game tile for a group, wired to the session and the download queue.
class GroupTile extends StatelessWidget {
  const GroupTile(this.group, {super.key, this.consoleId, this.width, this.subtitle, required this.onTap});
  final GameGroup group;
  final String? consoleId;
  final double? width;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = group.primary;
    final console = consoleId != null ? s.consoleById(consoleId!) : s.consoleForPlatform(rom.platformId);
    return GameTile(
      title: rom.name,
      subtitle: subtitle ?? group.subtitle(consoleId == null ? rom.platformName : rom.regions.firstOrNull),
      coverUrl: s.coverFor(rom),
      accent: accentFor(console),
      own: s.ownership(group.versions, console?.id),
      job: activeJob(context.downloads, group.ids),
      onTap: onTap,
      width: width,
    );
  }
}

/// Square platform card in the style of RomM's platform grid.
class ConsoleTile extends StatelessWidget {
  const ConsoleTile(this.console, {super.key, required this.count, required this.available, required this.onTap});
  final Console console;
  final int? count;
  final bool available;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AspectRatio(
      aspectRatio: 1,
      child: Glass(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  colors: [Colors.white.withValues(alpha: 0.16), Colors.transparent],
                ),
              ),
              child: Opacity(
                opacity: available ? 1 : 0.35,
                child: FractionallySizedBox(widthFactor: 0.8, heightFactor: 0.8, child: ConsoleIcon(console)),
              ),
            ),
          ),
          Text(console.shortName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: t.titleSmall?.copyWith(color: available ? Xb.text : Xb.textFaint)),
          Text(
            !available
                ? 'Not on server'
                : count == null
                    ? ''
                    : count == 1
                        ? '1 game'
                        : '$count games',
            maxLines: 1,
            style: t.labelSmall?.copyWith(color: Xb.textDim),
          ),
        ]),
      ),
    );
  }
}

/// Settings row with a switch.
class ToggleRow extends StatelessWidget {
  const ToggleRow(this.title, this.subtitle, this.value, this.onChanged, {super.key});
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Xb.textDim)),
            ]),
          ),
          const SizedBox(width: 12),
          Switch(value: value, onChanged: onChanged),
        ]),
      );
}

class SettingsHeader extends StatelessWidget {
  const SettingsHeader(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 8),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Xb.greenBright)),
      );
}

/// Glass card with the standard settings padding.
class SettingsCard extends StatelessWidget {
  const SettingsCard({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Glass(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        onTap: onTap,
        child: SizedBox(width: double.infinity, child: child),
      );
}

/// A blurred copy of [url] filling its parent: the game and featured backdrops.
class BlurredArt extends StatelessWidget {
  const BlurredArt(this.url, {super.key, this.sigma = 30, this.opacity = 0.6});
  final String? url;
  final double sigma;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    if (url == null) return const SizedBox.shrink();
    return Opacity(
      opacity: opacity,
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp),
        child: RommImage(url, fit: BoxFit.cover),
      ),
    );
  }
}

// ---------------------------------------------------------------------- palette

final _paletteCache = <String, GamePalette>{};

/// Colours pulled from a game's cover art (accent for buttons, dark tones for the
/// backdrop). Falls back to the console maker's colours.
Future<GamePalette> paletteFor(RommSession s, String? coverUrl, String? maker) async {
  final fallback = GamePalette.forMaker(maker);
  if (coverUrl == null) return fallback;
  final cached = _paletteCache[coverUrl];
  if (cached != null) return cached;
  try {
    final file = await s.imageFile(coverUrl);
    final provider = ResizeImage(FileImage(file), width: 160);
    final scheme = await ColorScheme.fromImageProvider(provider: provider, brightness: Brightness.dark);
    final light = await ColorScheme.fromImageProvider(provider: provider);
    final p = GamePalette(
      GamePalette.readable(light.primary),
      scheme.primary,
      Color.lerp(scheme.primaryContainer, Colors.black, 0.55)!,
    );
    return _paletteCache[coverUrl] = p;
  } catch (_) {
    return fallback;
  }
}
