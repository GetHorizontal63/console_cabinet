import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

// ---------------------------------------------------------------- brand

/// The cabinet glyph: a tall box with two shelves and one lit drawer.
class CcGlyph extends StatelessWidget {
  const CcGlyph({super.key, this.width = 30});
  final double width;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(width, width * 34 / 30), painter: _GlyphPainter(Cc.fg, Cc.accent));
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.fg, this.accent);
  final Color fg;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 30);
    final stroke = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(
      Path()
        ..moveTo(2, 6)
        ..lineTo(8, 1)
        ..lineTo(28, 1)
        ..lineTo(28, 33)
        ..lineTo(2, 33)
        ..close(),
      stroke,
    );
    stroke.strokeWidth = 1.5;
    canvas.drawLine(const Offset(2, 12.5), const Offset(28, 12.5), stroke);
    canvas.drawLine(const Offset(2, 22.5), const Offset(28, 22.5), stroke);
    canvas.drawRect(const Rect.fromLTWH(19, 15.5, 5, 4), Paint()..color = accent);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.fg != fg || old.accent != accent;
}

/// Glyph plus the two-line wide-tracked wordmark.
class CcLogo extends StatelessWidget {
  const CcLogo({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        CcGlyph(width: compact ? 22 : 30),
        SizedBox(width: compact ? 10 : 12),
        TrackedText('CONSOLE\nCABINET', style: CcType.kicker(compact ? 8 : 9, color: Cc.fg, height: 1.6)),
      ]);
}

// ---------------------------------------------------------------- marks

/// Accent ring with a centre dot: the marker before page titles.
class TargetDot extends StatelessWidget {
  const TargetDot({super.key, this.size = 16, this.glow = true, this.filled = true});
  final double size;
  final bool glow;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Cc.accent, width: size >= 12 ? 2 : 1.5),
          boxShadow: glow ? [BoxShadow(color: Cc.accent.withValues(alpha: 0.55), blurRadius: size * 0.8)] : null,
        ),
        child: filled
            ? Container(
                width: size * 0.375,
                height: size * 0.375,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Cc.accent),
              )
            : null,
      );
}

/// Plain accent ring: the marker before row and settings headings.
class RingDot extends StatelessWidget {
  const RingDot({super.key, this.size = 10});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Cc.accent, width: 2)),
      );
}

/// Tiny catalogue code in the margin of the grid, like "LIB-01 ▾".
class CodeLabel extends StatelessWidget {
  const CodeLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => TrackedText(text.toUpperCase(), style: CcType.code());
}

/// Target dot, heavy upper-case title, and an optional second line in [Cc.second].
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.code, this.second, this.size = 50, this.trailing, this.maxLines = 2});
  final String title;
  final String? code;
  final String? second;
  final double size;
  final Widget? trailing;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final dot = size >= 36 ? 16.0 : 14.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (code != null)
        Padding(padding: EdgeInsets.only(left: dot + 6, bottom: 8), child: CodeLabel(code!)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: EdgeInsets.only(top: (size * 1.08 - dot) / 2), child: TargetDot(size: dot)),
        SizedBox(width: size >= 36 ? 14 : 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TrackedText(title.toUpperCase(),
                maxLines: maxLines, overflow: TextOverflow.ellipsis, style: CcType.display(size)),
            if (second != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TrackedText(second!.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CcType.display(math.max(14.0, size * 0.44), color: Cc.second)),
              ),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]),
    ]);
  }
}

class _Notch extends StatelessWidget {
  const _Notch();

  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(8, 8), painter: _NotchPainter(Cc.fgA(0.5)));
}

class _NotchPainter extends CustomPainter {
  _NotchPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawLine(
        Offset(0, size.height),
        Offset(size.width, 0),
        Paint()
          ..color = color
          ..strokeWidth = 1,
      );

  @override
  bool shouldRepaint(_NotchPainter old) => old.color != color;
}

/// Full-width hairline that steps down around a centred label, with slanted notches.
class SectionRule extends StatelessWidget {
  const SectionRule(this.label, {super.key, this.size = 13});
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final rule = Cc.fgA(0.3);
    return SizedBox(
      height: size + 24,
      child: Row(children: [
        Expanded(child: Container(height: 1, color: rule)),
        const _Notch(),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: TrackedText(label.toUpperCase(), style: CcType.label(size, color: Cc.fg)),
        ),
        const Padding(padding: EdgeInsets.only(top: 14), child: _Notch()),
        Expanded(
          child: Padding(padding: const EdgeInsets.only(top: 12), child: Container(height: 1, color: rule)),
        ),
      ]),
    );
  }
}

/// Ring dot, label and a hairline to the edge: heads settings blocks and rows.
class BlockHeader extends StatelessWidget {
  const BlockHeader(this.label, {super.key, this.size = 12});
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => Row(children: [
        const RingDot(),
        const SizedBox(width: 10),
        Flexible(
          child: TrackedText(label.toUpperCase(),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.label(size, color: Cc.fg)),
        ),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: Cc.lineFaint)),
      ]);
}

// ---------------------------------------------------------------- buttons

enum CcButtonKind { accent, inverse, outline }

/// Rectangular button with spaced capitals.
/// accent: filled with the colourway; inverse: white on black (black on paper);
/// outline: hairline frame.
class CcButton extends StatelessWidget {
  const CcButton(
    this.label,
    this.onPressed, {
    super.key,
    this.kind = CcButtonKind.outline,
    this.icon,
    this.trailingIcon,
    this.expand = false,
    this.height = 42,
    this.fontSize = 10.5,
    this.selected = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final CcButtonKind kind;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool expand;
  final double height;
  final double fontSize;

  /// An outline button that is switched on (Now playing, Has games).
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final k = selected && kind == CcButtonKind.outline ? CcButtonKind.accent : kind;
    var (bg, fg, border) = switch (k) {
      CcButtonKind.accent => (Cc.accent, Cc.onAccent, Cc.accent),
      CcButtonKind.inverse => (Cc.fg, Cc.bg, Cc.fg),
      CcButtonKind.outline => (Colors.transparent, Cc.fg, Cc.fgA(0.22)),
    };
    if (!enabled) {
      bg = k == CcButtonKind.outline ? Colors.transparent : Cc.raised;
      fg = Cc.faint;
      border = Cc.lineFaint;
    }
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 8)],
        Flexible(
          child: TrackedText(label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: CcType.label(fontSize, color: fg, spacing: fontSize * 0.22)),
        ),
        if (trailingIcon != null) ...[const SizedBox(width: 10), Icon(trailingIcon, size: 14, color: fg)],
      ],
    );
    return SizedBox(
      height: height,
      width: expand ? double.infinity : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: border),
          boxShadow: k == CcButtonKind.accent && enabled ? Cc.glow(0.42, 20) : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onPressed,
            child: Padding(padding: EdgeInsets.symmetric(horizontal: height >= 40 ? 20 : 14), child: content),
          ),
        ),
      ),
    );
  }
}

/// Square framed icon button.
class CcIconBox extends StatelessWidget {
  const CcIconBox(this.icon, this.onPressed, {super.key, required this.tooltip, this.size = 38, this.busy = false});
  final IconData icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final double size;
  final bool busy;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: SizedBox.square(
          dimension: size,
          child: DecoratedBox(
            decoration: BoxDecoration(border: Border.all(color: Cc.fgA(0.2))),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: busy ? null : onPressed,
                child: Center(
                  child: busy
                      ? SizedBox.square(
                          dimension: 14, child: CircularProgressIndicator(strokeWidth: 1.5, color: Cc.accent))
                      : Icon(icon, size: 16, color: onPressed == null ? Cc.faint : Cc.fg),
                ),
              ),
            ),
          ),
        ),
      );
}

/// The « tab that hangs from the bottom-left edge of pushed screens.
class BackTab extends StatelessWidget {
  const BackTab({super.key, this.onPressed, this.compact = false});
  final VoidCallback? onPressed;

  /// Desktop size: 28 × 54. Otherwise a 44 × 60 touch target.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final side = BorderSide(color: Cc.fgA(0.25));
    return Tooltip(
      message: 'Back',
      child: SizedBox(
        width: compact ? 28 : 44,
        height: compact ? 54 : 60,
        child: DecoratedBox(
          decoration: BoxDecoration(color: Cc.bg, border: Border(top: side, left: side, right: side)),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPressed ?? () => Navigator.of(context).maybePop(),
              child: Align(
                alignment: Alignment.topCenter,
                child: Padding(
                  padding: EdgeInsets.only(top: compact ? 12 : 14),
                  child: Icon(Icons.keyboard_double_arrow_left, size: 16, color: Cc.fg),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- tabs & switches

class TabItem<T> {
  const TabItem(this.value, this.label, {this.kicker});
  final T value;
  final String label;
  final String? kicker;
}

/// Labels separated by hairlines; the chosen one is white with an accent underline.
class UnderlineTabs<T> extends StatelessWidget {
  const UnderlineTabs({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.size = 12,
    this.scroll = true,
  });

  final List<TabItem<T>> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final double size;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final row = Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
      for (final (i, it) in items.indexed) ...[
        if (i > 0)
          Container(
            width: 1,
            height: size * 1.8,
            margin: EdgeInsets.fromLTRB(size + 2, 0, size + 2, 8),
            color: Cc.fgA(0.18),
          ),
        _tab(it),
      ],
    ]);
    return scroll ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: row) : row;
  }

  Widget _tab(TabItem<T> it) {
    final on = it.value == selected;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        onTap: () => onSelected(it.value),
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: IntrinsicWidth(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (it.kicker != null) ...[
                TrackedText(it.kicker!.toUpperCase(),
                    textAlign: TextAlign.center, style: CcType.kicker(size * 0.62, color: on ? Cc.fg : Cc.mute)),
                const SizedBox(height: 3),
              ],
              TrackedText(it.label.toUpperCase(),
                  textAlign: TextAlign.center, style: CcType.label(size, color: on ? Cc.fg : Cc.mute)),
              const SizedBox(height: 6),
              Container(height: 2, color: on ? Cc.accent : Colors.transparent),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Square switch: accent track with a square thumb when on.
class CcToggle extends StatelessWidget {
  const CcToggle(this.value, this.onChanged, {super.key, this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value,
        label: label,
        child: InkWell(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: SizedBox(
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 38,
                height: 20,
                decoration: BoxDecoration(
                  color: value ? Cc.accent : Cc.raised,
                  border: Border.all(color: value ? Cc.accent : Cc.fgA(0.18)),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 150),
                  alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Container(width: 14, height: 14, color: value ? Cc.onAccent : Cc.dim),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Square check box. [onAccent] for boxes drawn on an accent-filled card.
class CcCheck extends StatelessWidget {
  const CcCheck(this.value, {super.key, this.size = 18, this.onAccent = false});
  final bool value;
  final double size;
  final bool onAccent;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: value && !onAccent ? Cc.accent : Colors.transparent,
          border: Border.all(
            color: value ? (onAccent ? Cc.onAccent : Cc.accent) : (onAccent ? Cc.onAccent : Cc.fgA(0.4)),
            width: 1.5,
          ),
        ),
        child: value ? Icon(Icons.check, size: size * 0.66, color: Cc.onAccent) : null,
      );
}

/// Small accent block label: ON DEVICE, badge counts. [muted] is a dark chip.
class CcTag extends StatelessWidget {
  const CcTag(this.text, {super.key, this.size = 8.5, this.muted = false});
  final String text;
  final double size;
  final bool muted;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * 0.75, vertical: size * 0.42),
        color: muted ? const Color(0xD9000000) : Cc.accent,
        child: TrackedText(text.toUpperCase(),
            maxLines: 1, style: CcType.label(size, color: muted ? Colors.white : Cc.onAccent)),
      );
}

// ---------------------------------------------------------------- lines & meters

/// Thin progress: a hairline track, a 2px accent fill, and optionally a dot at the end.
/// A null [value] shows an indeterminate bar.
class TrackLine extends StatelessWidget {
  const TrackLine(this.value, {super.key, this.dot = false, this.height = 10, this.base});
  final double? value;
  final bool dot;
  final double height;

  /// Track colour; defaults to [Cc.fg] at 25%. Pass white for lines over cover art.
  final Color? base;

  @override
  Widget build(BuildContext context) {
    final track = base ?? Cc.fgA(0.25);
    final v = value;
    if (v == null) {
      return SizedBox(
        height: height,
        child: Center(child: LinearProgressIndicator(minHeight: 2, color: Cc.accent, backgroundColor: track)),
      );
    }
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth.isFinite ? box.maxWidth : 120.0;
      final x = w * v.clamp(0.0, 1.0).toDouble();
      return SizedBox(
        height: height,
        width: w,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: 0, right: 0, top: height / 2 - 0.5, height: 1, child: ColoredBox(color: track)),
          Positioned(left: 0, width: x, top: height / 2 - 1, height: 2, child: ColoredBox(color: Cc.accent)),
          if (dot)
            Positioned(
              left: x - 5,
              top: height / 2 - 5,
              width: 10,
              height: 10,
              child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: Cc.fg)),
            ),
        ]),
      );
    });
  }
}

/// Draggable [TrackLine]: label and value above, commits once the drag ends.
class TrackSlider extends StatefulWidget {
  const TrackSlider({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.format,
    required this.onCommit,
  });

  final String label;
  final int value;
  final int max;
  final String Function(int) format;
  final ValueChanged<int> onCommit;

  @override
  State<TrackSlider> createState() => _TrackSliderState();
}

class _TrackSliderState extends State<TrackSlider> {
  late double _v = widget.value.toDouble();

  @override
  void didUpdateWidget(TrackSlider old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _v = widget.value.toDouble();
  }

  void _commit() {
    if (_v.round() != widget.value) widget.onCommit(_v.round());
  }

  void _step(int d) {
    setState(() => _v = (_v + d).clamp(0, widget.max).toDouble());
    _commit();
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.format(_v.round());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        TrackedText(widget.label.toUpperCase(), style: CcType.kicker(8, color: Cc.dim)),
        const Spacer(),
        TrackedText(shown, style: CcType.label(11, color: Cc.fg)),
      ]),
      const SizedBox(height: 4),
      Semantics(
        slider: true,
        label: widget.label,
        value: shown,
        onIncrease: () => _step(widget.max >= 50 ? 5 : 1),
        onDecrease: () => _step(widget.max >= 50 ? -5 : -1),
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          void at(double x) => setState(() => _v = (x / w * widget.max).clamp(0, widget.max).toInt().round().toDouble());
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => at(d.localPosition.dx),
            onTapUp: (_) => _commit(),
            onHorizontalDragUpdate: (d) => at(d.localPosition.dx),
            onHorizontalDragEnd: (_) => _commit(),
            child: SizedBox(height: 28, child: Center(child: TrackLine(_v / widget.max, dot: true, height: 14))),
          );
        }),
      ),
    ]);
  }
}

/// White shield badge with a big value and a small caption (Region, Size, Score).
class Shield extends StatelessWidget {
  const Shield(this.top, this.bottom, {super.key, this.width = 50});
  final String top;
  final String bottom;
  final double width;

  @override
  Widget build(BuildContext context) => ClipPath(
        clipper: _ShieldClipper(),
        child: Container(
          width: width,
          height: width * 58 / 50,
          color: Cc.fg,
          padding: EdgeInsets.fromLTRB(3, width * 0.2, 3, 0),
          alignment: Alignment.topCenter,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(top.toUpperCase(),
                  maxLines: 1,
                  style: TextStyle(fontSize: width * 0.17, fontWeight: FontWeight.w800, color: Cc.bg)),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(bottom,
                  maxLines: 1,
                  style: TextStyle(fontSize: width * 0.14, fontWeight: FontWeight.w600, color: Cc.bg)),
            ),
          ]),
        ),
      );
}

class _ShieldClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..moveTo(0, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height * 0.58)
    ..lineTo(s.width / 2, s.height)
    ..lineTo(0, s.height * 0.58)
    ..close();

  @override
  bool shouldReclip(_ShieldClipper old) => false;
}

/// Big number with a kicker caption and an accent rule on the left.
class StatBlock extends StatelessWidget {
  const StatBlock(this.value, this.label, {super.key, this.size = 34});
  final String value;
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.only(left: 14),
        decoration: BoxDecoration(border: Border(left: BorderSide(color: Cc.accent, width: 2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          TrackedText(value, style: CcType.display(size)),
          const SizedBox(height: 4),
          TrackedText(label.toUpperCase(), style: CcType.kicker(size * 0.23, color: Cc.dim)),
        ]),
      );
}

/// Greyscale and darken a child: the unfocused cards in carousels and rails.
class Dimmed extends StatelessWidget {
  const Dimmed({super.key, required this.child, this.brightness = 0.6, this.grey = true});
  final Widget child;
  final double brightness;
  final bool grey;

  @override
  Widget build(BuildContext context) {
    final b = brightness;
    final m = grey
        ? <double>[
            0.2126 * b, 0.7152 * b, 0.0722 * b, 0, 0, //
            0.2126 * b, 0.7152 * b, 0.0722 * b, 0, 0,
            0.2126 * b, 0.7152 * b, 0.0722 * b, 0, 0,
            0, 0, 0, 1, 0,
          ]
        : <double>[
            b, 0, 0, 0, 0, //
            0, b, 0, 0, 0,
            0, 0, b, 0, 0,
            0, 0, 0, 1, 0,
          ];
    return ColorFiltered(colorFilter: ColorFilter.matrix(m), child: child);
  }
}

/// Tall column fading from the accent into the page: the concept's portrait strip.
class PortraitColumn extends StatelessWidget {
  const PortraitColumn({super.key, this.child, this.strength = 1, this.grey = false, this.borders = false});
  final Widget? child;

  /// 1 = full accent at the top; lower for a darker column.
  final double strength;

  /// Neutral grey instead of the accent (the profile strip).
  final bool grey;
  final bool borders;

  @override
  Widget build(BuildContext context) {
    final top = grey ? Color.lerp(Cc.bg, Cc.glowTop, 0.9)! : Cc.accentInto(strength);
    final mid = grey ? Color.lerp(Cc.bg, Cc.glowTop, 0.35)! : Cc.accentInto(strength * 0.35);
    final side = BorderSide(color: Cc.lineFaint);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: const Alignment(-0.15, -1),
          end: const Alignment(0.15, 1),
          colors: [top, mid, Cc.bg],
          stops: const [0, 0.4, 0.85],
        ),
        border: borders ? Border(left: side, right: side) : null,
      ),
      child: child ?? const SizedBox.expand(),
    );
  }
}

/// Fades its child out towards the bottom, into the page.
class FadeDown extends StatelessWidget {
  const FadeDown({super.key, required this.child, this.from = 0.45});
  final Widget child;
  final double from;

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.white, Colors.transparent],
          stops: [from, 1],
        ).createShader(r),
        child: child,
      );
}

// ---------------------------------------------------------------- pickers

/// Centre card in colour between accent rules, neighbours greyscale and smaller,
/// « » chevrons and a track line with the position. Swipe or use the arrows.
class FocusCarousel<T> extends StatefulWidget {
  const FocusCarousel({
    super.key,
    required this.items,
    required this.card,
    required this.onOpen,
    this.mobile = false,
  });

  final List<T> items;

  /// Builds a card's art and labels. [centre] is true for the focused card.
  final Widget Function(BuildContext context, T item, bool centre) card;
  final ValueChanged<T> onOpen;
  final bool mobile;

  @override
  State<FocusCarousel<T>> createState() => _FocusCarouselState<T>();
}

class _FocusCarouselState<T> extends State<FocusCarousel<T>> {
  int _i = 0;

  /// Wraps around, so both sides of the focused card always show games.
  void _go(int i) {
    final n = widget.items.length;
    if (n == 0) return;
    setState(() => _i = ((i % n) + n) % n);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (_i >= items.length) _i = math.max(0, items.length - 1);
    if (items.isEmpty) return const SizedBox.shrink();
    final m = widget.mobile;
    final n = items.length;
    final first = m ? const Size(190, 253) : const Size(250, 333);
    final stackH = first.height + 32;
    final gap = m ? 14.0 : 20.0;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(_i - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(_i + 1),
      },
      child: Focus(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth;
            final cx = w / 2;
            // As many rings of cards as fit the width, each a little smaller,
            // the outermost allowed to peek past the edge. Never more than
            // there are games, so nothing is shown twice.
            final sizes = <Size>[first];
            var used = first.width / 2;
            final minW = m ? 104.0 : 150.0;
            while (sizes.length < 9) {
              final nw = math.max(minW, sizes.last.width * 0.88);
              if (used + gap + nw * 0.6 > cx) break;
              used += gap + nw;
              sizes.add(Size(nw, nw * 4 / 3));
            }
            final reach = math.min(sizes.length - 1, (n - 1) ~/ 2);
            // Centre offsets for each ring of cards.
            final offs = <double>[0];
            for (var r = 1; r <= reach; r++) {
              offs.add(offs[r - 1] + sizes[r - 1].width / 2 + gap + sizes[r].width / 2);
            }
            final cards = <Widget>[];
            for (var r = reach; r >= 0; r--) {
              for (final sign in r == 0 ? const [1] : const [-1, 1]) {
                final idx = (((_i + sign * r) % n) + n) % n;
                final s = sizes[r];
                final left = cx + sign * offs[r] - s.width / 2;
                Widget card = widget.card(context, items[idx], r == 0);
                // Neighbours stay in colour, stepping down gently so they still read.
                if (r > 0) card = Dimmed(brightness: math.max(0.5, 0.9 - 0.1 * r), grey: false, child: card);
                cards.add(AnimatedPositioned(
                  key: ValueKey(idx),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  left: left,
                  top: (stackH - s.height) / 2,
                  width: s.width,
                  height: s.height,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: r == 0 ? Colors.transparent : Cc.lineFaint),
                      boxShadow: r == 0 ? Cc.glow(0.35, 40) : null,
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => r == 0 ? widget.onOpen(items[idx]) : _go(idx),
                        child: ClipRect(child: card),
                      ),
                    ),
                  ),
                ));
              }
            }
            final c = sizes[0];
            cards.addAll([
              Positioned(left: cx - c.width / 2 - 1, top: 0, width: 2, height: stackH, child: ColoredBox(color: Cc.accent)),
              Positioned(left: cx + c.width / 2 - 1, top: 0, width: 2, height: stackH, child: ColoredBox(color: Cc.accent)),
            ]);
            return GestureDetector(
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v < -150) _go(_i + 1);
                if (v > 150) _go(_i - 1);
              },
              child: SizedBox(height: stackH, width: w, child: Stack(clipBehavior: Clip.hardEdge, children: cards)),
            );
          }),
          SizedBox(height: m ? 14 : 22),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Row(children: [
              if (!m)
                IconButton(
                  tooltip: 'Previous',
                  onPressed: n > 1 ? () => _go(_i - 1) : null,
                  icon: Icon(Icons.keyboard_double_arrow_left, color: n > 1 ? Cc.fg : Cc.faint),
                ),
              Expanded(child: Container(height: 1, color: Cc.fgA(0.25))),
              const SizedBox(width: 12),
              TargetDot(size: m ? 10 : 12, filled: false),
              const SizedBox(width: 10),
              TrackedText('${(_i + 1).toString().padLeft(2, '0')} / ${items.length.toString().padLeft(2, '0')}',
                  style: CcType.code(color: Cc.dim)),
              const SizedBox(width: 12),
              Expanded(child: Container(height: 1, color: Cc.fgA(0.25))),
              if (!m)
                IconButton(
                  tooltip: 'Next',
                  onPressed: n > 1 ? () => _go(_i + 1) : null,
                  icon: Icon(Icons.keyboard_double_arrow_right, color: n > 1 ? Cc.fg : Cc.faint),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Vertical rail picker (the concept's year picker): the chosen entry is large
/// between accent rules, neighbours step down in size.
class VersionRail extends StatelessWidget {
  const VersionRail({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.title,
    this.footer,
    this.width = 200,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final String? title;
  final String? footer;
  final double width;

  @override
  Widget build(BuildContext context) {
    Widget entry(int j) {
      final o = (j - index).abs();
      final style = switch (o) {
        0 => CcType.kicker(19, color: Cc.fg, weight: FontWeight.w800),
        1 => CcType.kicker(14, color: Cc.dim),
        _ => CcType.kicker(10, color: Cc.faint),
      };
      final text = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(labels[j].toUpperCase(), maxLines: 1, style: style),
      );
      return Semantics(
        selected: o == 0,
        button: true,
        child: InkWell(
          onTap: () => onChanged(j),
          child: Container(
            width: width,
            padding: EdgeInsets.symmetric(vertical: o == 0 ? 10 : 6, horizontal: 4),
            decoration: o == 0
                ? BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: Cc.accent)))
                : null,
            child: Center(child: text),
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (title != null) ...[
          TrackedText(title!.toUpperCase(), style: CcType.kicker(8, color: Cc.dim)),
          const SizedBox(height: 10),
        ],
        IconButton(
          tooltip: 'Previous version',
          onPressed: index > 0 ? () => onChanged(index - 1) : null,
          icon: Icon(Icons.keyboard_double_arrow_up, color: index > 0 ? Cc.fg : Cc.faint),
        ),
        for (var j = index - 2; j <= index + 2; j++)
          if (j >= 0 && j < labels.length) entry(j),
        IconButton(
          tooltip: 'Next version',
          onPressed: index < labels.length - 1 ? () => onChanged(index + 1) : null,
          icon: Icon(Icons.keyboard_double_arrow_down, color: index < labels.length - 1 ? Cc.fg : Cc.faint),
        ),
        if (footer != null) ...[
          const SizedBox(height: 10),
          Text(footer!, textAlign: TextAlign.center, style: CcType.body(10.5, color: Cc.mute)),
        ],
      ]),
    );
  }
}

/// A labelled text field: small upper-case label over a square input.
class CcField extends StatelessWidget {
  const CcField(
    this.label,
    this.controller, {
    super.key,
    this.hint,
    this.obscure = false,
    this.keyboardType,
    this.action,
    this.onSubmitted,
    this.onChanged,
    this.suffix,
    this.autofocus = false,
    this.prefixIcon,
  });

  final String? label;
  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final Widget? suffix;
  final bool autofocus;
  final IconData? prefixIcon;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (label != null) ...[
          TrackedText(label!.toUpperCase(), style: CcType.label(10, color: Cc.dim)),
          const SizedBox(height: 6),
        ],
        TextField(
          controller: controller,
          obscureText: obscure,
          autocorrect: false,
          autofocus: autofocus,
          keyboardType: keyboardType,
          textInputAction: action,
          onSubmitted: onSubmitted,
          onChanged: onChanged,
          style: CcType.body(13, color: Cc.fg),
          decoration: InputDecoration(
            hintText: hint,
            suffixIcon: suffix,
            prefixIcon: prefixIcon == null ? null : Icon(prefixIcon, size: 16),
          ),
        ),
      ]);
}

/// Square dialog in the app's look: accent left rule, wide-tracked kicker,
/// heavy title, body and a row of buttons.
class CcDialog extends StatelessWidget {
  const CcDialog({super.key, required this.title, required this.body, this.kicker, this.code, this.actions = const []});
  final String title;
  final String? kicker;
  final String? code;
  final Widget body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final mobile = MediaQuery.sizeOf(context).width < 840;
    return Dialog(
      backgroundColor: Cc.raised,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: mobile ? 16 : 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero, side: BorderSide(color: Cc.line)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: DecoratedBox(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: Cc.accent, width: 3))),
          child: Padding(
            padding: EdgeInsets.fromLTRB(mobile ? 18 : 26, mobile ? 18 : 24, mobile ? 18 : 26, mobile ? 16 : 22),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (kicker != null || code != null)
                Row(children: [
                  if (kicker != null) Expanded(child: TrackedText(kicker!.toUpperCase(), style: CcType.kicker(10, color: Cc.fg))),
                  if (code != null) CodeLabel(code!),
                ]),
              const SizedBox(height: 8),
              // The dot rides on the end of the title's last line, centred on it.
              Text.rich(
                TextSpan(text: title.toUpperCase(), children: const [
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(padding: EdgeInsets.only(left: 10), child: TargetDot(size: 11)),
                  ),
                ]),
                style: CcType.display(mobile ? 22 : 28),
              ),
              const SizedBox(height: 16),
              Flexible(child: SingleChildScrollView(child: body)),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 22),
                Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
