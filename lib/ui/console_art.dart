import 'package:flutter/material.dart';

import '../models/catalog.dart';
import 'theme.dart';

/// Photos of the consoles, bundled with the app (assets/consoles/<id>.webp,
/// made from docs/img/consoles). Consoles without one show their name.
const _withArt = {
  'nes', 'snes', 'gb', 'gbc', 'gba', 'n64', 'ds', '3ds', 'gc', 'wii', 'wiiu', 'switch', 'switch2', //
  'ps1', 'ps2', 'ps3', 'psp', 'vita', 'xbox', 'xbox360', 'genesis', 'gamegear', 'atari2600', 'atari5200',
};

/// The bundled photo for [consoleId], or null.
String? consoleArt(String consoleId) => _withArt.contains(consoleId) ? 'assets/consoles/$consoleId.webp' : null;

/// A console in the Home wheel: its photo on a soft glow, then maker, year,
/// name and how many games the library has for it.
class ConsoleWheelCard extends StatelessWidget {
  const ConsoleWheelCard(this.console, {super.key, required this.games, required this.big, required this.centre});
  final Console console;
  final int games;
  final bool big;
  final bool centre;

  @override
  Widget build(BuildContext context) {
    final art = consoleArt(console.id);
    return Stack(fit: StackFit.expand, children: [
      DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -0.25),
            radius: 0.9,
            colors: [Color.lerp(Cc.ink, centre ? Cc.accent : Cc.glowTop, centre ? 0.35 : 0.9)!, Cc.ink],
          ),
        ),
      ),
      Positioned(
        left: 14,
        right: 14,
        top: big ? 26 : 18,
        bottom: big ? 96 : 80,
        child: art == null
            ? Center(
                child: TrackedText(console.shortName.toUpperCase(),
                    textAlign: TextAlign.center, style: CcType.display(big ? 30 : 24, color: Cc.fgA(0.85))),
              )
            : Image.asset(art, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
      ),
      Positioned(
        left: 12,
        right: 12,
        bottom: big ? 20 : 16,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TrackedText([console.maker, if (console.year != null) '${console.year}'].join(' · ').toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CcType.kicker(big ? 9 : 8, color: Cc.dim)),
          const SizedBox(height: 6),
          TrackedText(console.shortName.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: CcType.display(big ? 19 : 16, color: Cc.fg)),
          const SizedBox(height: 4),
          Text('$games game${games == 1 ? '' : 's'}',
              textAlign: TextAlign.center, style: CcType.body(big ? 11 : 10, color: Cc.mute)),
        ]),
      ),
    ]);
  }
}
