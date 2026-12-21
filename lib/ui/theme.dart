import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Console Cabinet's palette: black, hairline greys, white, and one crimson
/// accent with a magenta partner for second title lines.
class Cc {
  static const black = Color(0xFF000000);
  static const ink = Color(0xFF0B0B0D);
  static const panel = Color(0xE60F0F11);
  static const raised = Color(0xFF18181B);
  static const line = Color(0x2EFFFFFF);
  static const lineFaint = Color(0x17FFFFFF);
  static const crimson = Color(0xFFE01747);
  static const crimsonHot = Color(0xFFF2295A);
  static const magenta = Color(0xFFE21472);
  static const wash = Color(0x38E01747);
  static const white = Color(0xFFFFFFFF);
  static const text = Color(0xFFF1F1F2);
  static const dim = Color(0xFFA2A2A8);
  static const faint = Color(0xFF66666C);
  static const warn = Color(0xFFFFB648);
  static const error = Color(0xFFFF5C6C);
}

/// Montserrat in the cuts the design uses: heavy titles, wide-tracked kickers,
/// bold uppercase labels, regular body copy.
class CcType {
  static TextStyle _m(double size, FontWeight w, {double spacing = 0, Color color = Cc.text, double? height}) =>
      GoogleFonts.montserrat(fontSize: size, fontWeight: w, letterSpacing: spacing, color: color, height: height);

  /// Heavy page and section titles.
  static TextStyle display(double size, {Color color = Cc.white}) =>
      _m(size, FontWeight.w800, spacing: size * 0.05, color: color, height: 1.08);

  /// Bold titles that are not uppercase: game names in lists.
  static TextStyle title(double size, {Color color = Cc.white}) =>
      _m(size, FontWeight.w700, spacing: size * 0.01, color: color, height: 1.2);

  /// The wide-tracked line that sits above a title.
  static TextStyle kicker(double size, {Color color = Cc.text, FontWeight weight = FontWeight.w500}) =>
      _m(size, weight, spacing: size * 0.42, color: color);

  /// Navigation, button and tag labels.
  static TextStyle label(double size, {Color color = Cc.text, double spacing = 0.8}) =>
      _m(size, FontWeight.w700, spacing: spacing, color: color);

  static TextStyle body(double size, {Color color = Cc.dim}) => _m(size, FontWeight.w400, color: color, height: 1.5);

  /// Tiny catalogue codes in the margins of the grid.
  static TextStyle code({Color color = Cc.faint}) => _m(8.5, FontWeight.w500, spacing: 1.2, color: color);
}

/// Square corners everywhere: the design has no rounded tiles.
const tileRadius = BorderRadius.zero;

/// A framed panel: near-black fill behind a hairline border.
BoxDecoration plate({
  BorderRadius radius = tileRadius,
  Color line = Cc.line,
  double strength = 1,
}) =>
    BoxDecoration(
      borderRadius: radius,
      color: Color.lerp(Cc.panel, Cc.raised, (strength - 1).clamp(0.0, 1.0)),
      border: Border.all(color: line),
    );

/// A framed panel widget. [selected] adds the crimson border and left rule.
class Plate extends StatelessWidget {
  const Plate({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.radius = tileRadius,
    this.strength = 1,
    this.onTap,
    this.selected = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadius radius;
  final double strength;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final hot = selected || strength > 1.4;
    Widget body = Padding(padding: padding, child: child);
    if (hot) {
      body = DecoratedBox(
        decoration: const BoxDecoration(border: Border(left: BorderSide(color: Cc.crimson, width: 3))),
        child: body,
      );
    }
    if (onTap != null) {
      body = Material(
        type: MaterialType.transparency,
        child: InkWell(borderRadius: radius, onTap: onTap, child: body),
      );
    }
    return Container(
      margin: margin,
      decoration: plate(radius: radius, strength: strength, line: hot ? Cc.crimson : Cc.line),
      child: body,
    );
  }
}

/// Colours for a page: [primary] drives buttons and accents, [glow] and [deep]
/// tint the black background.
class Accent {
  const Accent(this.primary, this.glow, this.deep);
  final Color primary;
  final Color glow;
  final Color deep;

  Color get onPrimary => primary.computeLuminance() > 0.55 ? Colors.black : Colors.white;

  static const app = Accent(Cc.crimson, Cc.magenta, Color(0xFF2A0710));

  /// Console-maker colours, used when a game has no usable cover.
  static Accent forMaker(String? maker) => switch (maker) {
        'Nintendo' => const Accent(Color(0xFFE4000F), Color(0xFFFF4D4D), Color(0xFF3D0005)),
        'Sony' => const Accent(Color(0xFF0070D1), Color(0xFF3DA0FF), Color(0xFF001F45)),
        'Microsoft' => const Accent(Color(0xFF107C10), Color(0xFF3FBF3F), Color(0xFF06290A)),
        'Sega' => const Accent(Color(0xFF1F5FB4), Color(0xFF4F8EE8), Color(0xFF0A1C40)),
        'Atari' => const Accent(Color(0xFFE0571B), Color(0xFFFF8A4C), Color(0xFF3D1404)),
        'Valve' => const Accent(Color(0xFF2A82C9), Color(0xFF66C0F4), Color(0xFF0E1A28)),
        _ => app,
      };

  /// Keeps a cover-derived accent usable for buttons and progress bars:
  /// not muddy-dark, not washed-out white.
  static Color readable(Color c) {
    final hsv = HSVColor.fromColor(c.withValues(alpha: 1));
    return hsv
        .withSaturation(math.max(hsv.saturation, 0.35))
        .withValue(hsv.value.clamp(0.55, 0.92))
        .toColor();
  }
}

/// The black page behind everything: hairline column grid, one faint accent
/// wash in the top-left corner.
class GridBackground extends StatelessWidget {
  const GridBackground({super.key, this.palette = Accent.app});
  final Accent palette;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: _GridPainter(palette)),
      );
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.p);
  final Accent p;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = Cc.black);
    final w = size.width, h = size.height;
    final o = Offset(w * 0.08, h * 0.05);
    final r = math.max(w, h) * 0.6;
    canvas.drawCircle(
      o,
      r,
      Paint()
        ..shader = RadialGradient(colors: [p.deep.withValues(alpha: 0.55), p.deep.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: o, radius: r)),
    );
    final line = Paint()
      ..color = Cc.lineFaint
      ..strokeWidth = 1;
    final cols = w >= 900 ? 6 : 3;
    for (var i = 1; i < cols; i++) {
      final x = (w * i / cols).roundToDouble() + 0.5;
      canvas.drawLine(Offset(x, 0), Offset(x, h), line);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.p != p;
}

/// Black, square-cornered theme for the whole app.
ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Cc.crimson,
    onPrimary: Cc.white,
    primaryContainer: Color(0xFF5A0A1E),
    onPrimaryContainer: Cc.white,
    secondary: Cc.magenta,
    onSecondary: Cc.white,
    secondaryContainer: Color(0xFF4A0A28),
    onSecondaryContainer: Cc.white,
    tertiary: Cc.warn,
    surface: Cc.ink,
    onSurface: Cc.text,
    onSurfaceVariant: Cc.dim,
    surfaceContainer: Cc.ink,
    surfaceContainerLow: Cc.ink,
    surfaceContainerHigh: Cc.raised,
    surfaceContainerHighest: Cc.raised,
    outline: Cc.line,
    outlineVariant: Cc.lineFaint,
    error: Cc.error,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
  );
  const square = RoundedRectangleBorder();
  const framed = RoundedRectangleBorder(side: BorderSide(color: Cc.line));
  OutlineInputBorder field(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: c, width: w));
  bool on(Set<WidgetState> s) => s.contains(WidgetState.selected);

  return base.copyWith(
    textTheme: GoogleFonts.montserratTextTheme(base.textTheme).apply(bodyColor: Cc.text, displayColor: Cc.white),
    highlightColor: Cc.crimson.withValues(alpha: 0.12),
    splashColor: Cc.crimson.withValues(alpha: 0.18),
    hoverColor: Cc.crimson.withValues(alpha: 0.08),
    focusColor: Cc.crimson.withValues(alpha: 0.22),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    cardTheme: const CardThemeData(margin: EdgeInsets.zero, color: Cc.panel, elevation: 0, shape: framed),
    dialogTheme: DialogThemeData(
      backgroundColor: Cc.ink,
      surfaceTintColor: Colors.transparent,
      shape: framed,
      titleTextStyle: CcType.display(20),
      contentTextStyle: CcType.body(13),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xB3000000),
      border: field(Cc.line),
      enabledBorder: field(Cc.line),
      focusedBorder: field(Cc.crimson, 1.5),
      disabledBorder: field(Cc.lineFaint),
      labelStyle: CcType.label(12, color: Cc.dim),
      floatingLabelStyle: CcType.label(12, color: Cc.crimson),
      hintStyle: CcType.body(13, color: Cc.faint),
      helperStyle: CcType.body(11, color: Cc.faint),
      prefixIconColor: Cc.dim,
      suffixIconColor: Cc.dim,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      selectedColor: Cc.crimson,
      labelStyle: CcType.label(11),
      side: const BorderSide(color: Cc.line),
      shape: square,
      showCheckmark: false,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.crimson : Cc.raised),
      thumbColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.white : Cc.dim),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.crimson : Cc.line),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: square,
      side: const BorderSide(color: Cc.dim),
      fillColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.crimson : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(Cc.white),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: Cc.crimson,
      inactiveTrackColor: Cc.line,
      thumbColor: Cc.white,
      overlayColor: Color(0x33E01747),
      trackHeight: 2,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Cc.crimson,
      linearTrackColor: Cc.line,
      circularTrackColor: Colors.transparent,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Cc.white,
        shape: square,
        textStyle: CcType.label(11, spacing: 1.8),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Cc.text, shape: square)),
    popupMenuTheme: PopupMenuThemeData(color: Cc.ink, shape: framed, textStyle: CcType.label(12)),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Cc.raised,
      contentTextStyle: CcType.body(13, color: Cc.text),
      shape: const Border(left: BorderSide(color: Cc.crimson, width: 3)),
      behavior: SnackBarBehavior.floating,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: const BoxDecoration(color: Cc.raised, border: Border.fromBorderSide(BorderSide(color: Cc.line))),
      textStyle: CcType.label(11),
    ),
    dividerTheme: const DividerThemeData(color: Cc.lineFaint, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: Cc.dim),
    scrollbarTheme: const ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Cc.line),
      radius: Radius.zero,
    ),
  );
}
