import 'dart:async';

import 'package:flutter/material.dart';

import '../../romm/featured.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// Wide glass card: box art on the left, details on a blurred, cover-tinted backdrop.
class FeaturedCard extends StatefulWidget {
  const FeaturedCard(this.f, {super.key, required this.onTap, this.width, this.height});
  final FeaturedGame f;
  final VoidCallback onTap;
  final double? width;
  final double? height;

  @override
  State<FeaturedCard> createState() => _FeaturedCardState();
}

class _FeaturedCardState extends State<FeaturedCard> {
  GamePalette? _pal;
  String? _for;

  void _loadPalette(String? cover, String? maker) {
    if (_for == cover && _pal != null) return;
    _for = cover;
    _pal = GamePalette.forMaker(maker);
    paletteFor(context.romm, cover, maker).then((p) {
      if (mounted && _for == cover) setState(() => _pal = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final rom = widget.f.group.primary;
    final console = s.consoleForPlatform(rom.platformId);
    final cover = s.coverFor(rom);
    _loadPalette(cover, console?.maker);
    final pal = _pal!;
    final own = s.ownership(widget.f.group.versions, console?.id);
    final tag = ownershipTag(own);
    final t = Theme.of(context).textTheme;
    const radius = BorderRadius.all(Radius.circular(22));

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: LinearGradient(colors: [pal.deep, pal.primary.withValues(alpha: 0.55), pal.deep]),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            child: Stack(fit: StackFit.expand, children: [
              BlurredArt(cover, sigma: 24, opacity: 0.55),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [
                    Colors.black.withValues(alpha: 0.15),
                    Colors.black.withValues(alpha: 0.65),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  AspectRatio(
                    aspectRatio: 3 / 4,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: tileRadius,
                        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Cover(cover, '', pal.primary),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (tag != null) tag,
                      const Spacer(),
                      Text(widget.f.label,
                          style: t.labelMedium
                              ?.copyWith(color: pal.primary, fontWeight: FontWeight.bold, letterSpacing: 1)),
                      const SizedBox(height: 4),
                      Text(rom.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(widget.f.detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                      Text(
                        rom.platformName +
                            (widget.f.group.versions.length > 1
                                ? ' · ${widget.f.group.versions.length} versions'
                                : ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.labelSmall?.copyWith(color: Colors.white.withValues(alpha: 0.6)),
                      ),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Portrait: swipeable carousel that advances every 7 seconds, with page dots.
class FeaturedPager extends StatefulWidget {
  const FeaturedPager(this.items, {super.key, required this.height, required this.onOpen});
  final List<FeaturedGame> items;
  final double height;
  final ValueChanged<FeaturedGame> onOpen;

  @override
  State<FeaturedPager> createState() => _FeaturedPagerState();
}

class _FeaturedPagerState extends State<FeaturedPager> {
  final _ctl = PageController(viewportFraction: 0.92);
  Timer? _timer;
  int _page = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 7), (_) {
      final n = widget.items.length;
      if (n < 2 || _dragging || !_ctl.hasClients) return;
      _ctl.animateToPage((_page + 1) % n, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Column(children: [
      SizedBox(
        height: widget.height,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null) _dragging = true;
            if (n is ScrollEndNotification) _dragging = false;
            return false;
          },
          child: PageView.builder(
            controller: _ctl,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: FeaturedCard(items[i], onTap: () => widget.onOpen(items[i])),
            ),
          ),
        ),
      ),
      if (items.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3),
                  color: Colors.white.withValues(alpha: i == _page ? 0.95 : 0.3),
                ),
              ),
          ]),
        ),
    ]);
  }
}
