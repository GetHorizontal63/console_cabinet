import 'package:flutter/material.dart';

import 'theme.dart';

/// A controller outline with the keyboard key for each button sitting on
/// that button, and under it the controller button that does the same. [keys] maps RetroPad buttons ('a', 'up', 'l2' …) to key
/// labels; unbound buttons show a dash. [consoleId] picks the button names
/// players know: Sony consoles get ✕ ○ □ △ and L1/R1.
class ControllerDiagram extends StatelessWidget {
  const ControllerDiagram({super.key, required this.keys, required this.consoleId, this.pad = const {}});
  final Map<String, String?> keys;
  final String consoleId;

  /// RetroPad button -> controller button that presses it (shown under the key).
  final Map<String, String> pad;

  static const _sony = {'psx', 'ps2', 'psp', 'ps3', 'psvita'};

  /// Where each button sits, as fractions of the diagram's width and height.
  static const _spots = {
    'l2': Offset(0.15, 0.07), 'l': Offset(0.29, 0.07), 'r': Offset(0.71, 0.07), 'r2': Offset(0.85, 0.07),
    'up': Offset(0.23, 0.36), 'left': Offset(0.10, 0.53), 'right': Offset(0.36, 0.53), 'down': Offset(0.23, 0.70),
    'x': Offset(0.77, 0.36), 'y': Offset(0.64, 0.53), 'a': Offset(0.90, 0.53), 'b': Offset(0.77, 0.70),
    'select': Offset(0.43, 0.33), 'start': Offset(0.57, 0.33),
    'l3': Offset(0.38, 0.86), 'r3': Offset(0.62, 0.86),
  };

  String _name(String b) {
    final sony = _sony.contains(consoleId);
    return switch (b) {
      'a' => sony ? '○' : 'A',
      'b' => sony ? '✕' : 'B',
      'x' => sony ? '△' : 'X',
      'y' => sony ? '□' : 'Y',
      'l' => sony ? 'L1' : 'L',
      'r' => sony ? 'R1' : 'R',
      'up' => 'UP',
      'down' => 'DOWN',
      'left' => 'LEFT',
      'right' => 'RIGHT',
      _ => b.toUpperCase(),
    };
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth;
        final h = w * 0.64;
        final chipW = (w * 0.125).clamp(44.0, 64.0).toDouble();
        final chipH = (h * (pad.isEmpty ? 0.15 : 0.19)).clamp(30.0, 50.0).toDouble();
        return SizedBox(
          width: w,
          height: h,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _PadPainter(fill: Cc.raised, stroke: Cc.fgA(0.28)))),
            for (final MapEntry(key: b, value: at) in _spots.entries)
              Positioned(
                left: at.dx * w - chipW / 2,
                top: at.dy * h - chipH / 2,
                width: chipW,
                height: chipH,
                child: _Chip(name: _name(b), keyLabel: keys[b], pad: pad[b]),
              ),
          ]),
        );
      });
}

class _Chip extends StatelessWidget {
  const _Chip({required this.name, required this.keyLabel, this.pad});
  final String name;
  final String? keyLabel;
  final String? pad;

  @override
  Widget build(BuildContext context) {
    final bound = keyLabel != null;
    return Container(
      decoration: BoxDecoration(
        color: bound ? Cc.panel : Cc.raised,
        border: Border.all(color: bound ? Cc.fgA(0.4) : Cc.lineFaint),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        TrackedText(name, maxLines: 1, style: CcType.kicker(7, color: bound ? Cc.accent : Cc.faint)),
        const SizedBox(height: 1),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(keyLabel ?? '—', maxLines: 1, style: CcType.label(11, color: bound ? Cc.fg : Cc.faint)),
        ),
        if (pad != null)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('PAD $pad', maxLines: 1, style: CcType.label(7.5, color: Cc.dim)),
          ),
      ]),
    );
  }
}

/// A generic two-grip controller body.
class _PadPainter extends CustomPainter {
  _PadPainter({required this.fill, required this.stroke});
  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.03, h * 0.2, w * 0.97, h * 0.74), Radius.circular(h * 0.22)));
    final leftGrip = Path()..addOval(Rect.fromLTRB(w * 0.02, h * 0.42, w * 0.36, h * 1.0));
    final rightGrip = Path()..addOval(Rect.fromLTRB(w * 0.64, h * 0.42, w * 0.98, h * 1.0));
    final outline = Path.combine(PathOperation.union, Path.combine(PathOperation.union, body, leftGrip), rightGrip);
    canvas.drawPath(outline, Paint()..color = fill);
    canvas.drawPath(
        outline,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    // Shoulder buttons along the top edge.
    final shoulder = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final x in [0.12, 0.68]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(w * x, h * 0.14, w * 0.2, h * 0.08), const Radius.circular(4)), shoulder);
    }
    // Stick wells.
    for (final x in [0.38, 0.62]) {
      canvas.drawCircle(Offset(w * x, h * 0.86), h * 0.11, shoulder);
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => old.fill != fill || old.stroke != stroke;
}
