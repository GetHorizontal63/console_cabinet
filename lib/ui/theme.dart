import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Glass palette: near-black base, greens, and translucent white "glass" layers.
/// Ported from romm_to_esde_downloader's Theme.kt.
class Xb {
  static const green = Color(0xFF107C10);
  static const greenBright = Color(0xFF4CD964);
  static const greenGlow = Color(0xFF9BF00B);
  static const bg = Color(0xFF040705);
  static const surface = Color(0x14FFFFFF); // 8% white glass
  static const surfaceHi = Color(0x1FFFFFFF); // 12%
  static const surfaceTop = Color(0x2EFFFFFF); // 18%
  static const outline = Color(0x33FFFFFF);
  static const solid = Color(0xF2141815); // dialogs and menus: frosted but readable
  static const text = Color(0xFFF4F6F4);
  static const textDim = Color(0xFFB4BAB5);
  static const textFaint = Color(0xFF7D847E);
  static const gold = Color(0xFFFFC83D);
  static const error = Color(0xFFFF6B6B);
}

const tileRadius = BorderRadius.all(Radius.circular(14));
const glassRadius = BorderRadius.all(Radius.circular(16));

/// Frosted glass panel: translucent gradient fill plus a light top edge.
BoxDecoration glass({
  BorderRadius radius = glassRadius,
  Color tint = Colors.white,
  double strength = 1,
}) =>
    BoxDecoration(
      borderRadius: radius,
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [tint.withValues(alpha: 0.13 * strength), tint.withValues(alpha: 0.05 * strength)],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: (0.18 * strength).clamp(0.0, 0.6))),
    );

/// A glass panel widget.
class Glass extends StatelessWidget {
  const Glass({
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
    final deco = glass(radius: radius, strength: strength).copyWith(
      border: selected ? Border.all(color: Colors.white, width: 1.5) : null,
    );
    Widget body = Padding(padding: padding, child: child);
    if (onTap != null) {
      body = Material(
        type: MaterialType.transparency,
        child: InkWell(borderRadius: radius, onTap: onTap, child: body),
      );
    }
    return Container(margin: margin, decoration: deco, child: body);
  }
}

/// Colours for a page: [primary] drives buttons and accents, [glow] and [deep] paint the background.
class GamePalette {
  const GamePalette(this.primary, this.glow, this.deep);
  final Color primary;
  final Color glow;
  final Color deep;

  Color get onPrimary => primary.computeLuminance() > 0.55 ? Colors.black : Colors.white;

  static const app = GamePalette(Xb.green, Color(0xFF1E9E3A), Color(0xFF07240C));

  /// Console-maker colours, used when a game has no usable cover.
  static GamePalette forMaker(String? maker) => switch (maker) {
        'Nintendo' => const GamePalette(Color(0xFFE4000F), Color(0xFFFF4D4D), Color(0xFF3D0005)),
        'Sony' => const GamePalette(Color(0xFF0070D1), Color(0xFF3DA0FF), Color(0xFF001F45)),
        'Microsoft' => const GamePalette(Color(0xFF107C10), Color(0xFF3FBF3F), Color(0xFF06290A)),
        'Sega' => const GamePalette(Color(0xFF1F5FB4), Color(0xFF4F8EE8), Color(0xFF0A1C40)),
        'Atari' => const GamePalette(Color(0xFFE0571B), Color(0xFFFF8A4C), Color(0xFF3D1404)),
        'Valve' => const GamePalette(Color(0xFF2A82C9), Color(0xFF66C0F4), Color(0xFF0E1A28)),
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

/// Ambient, slowly drifting glow behind everything; the glass panels "frost" it.
class GlassBackground extends StatefulWidget {
  const GlassBackground({super.key, this.palette = GamePalette.app});
  final GamePalette palette;

  @override
  State<GlassBackground> createState() => _GlassBackgroundState();
}

class _GlassBackgroundState extends State<GlassBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _t =
      AnimationController(vsync: this, duration: const Duration(seconds: 40))..repeat();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _t,
          builder: (_, __) => CustomPaint(
            size: Size.infinite,
            painter: _AmbientPainter(widget.palette, _t.value * 2 * math.pi),
          ),
        ),
      );
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(this.p, this.t);
  final GamePalette p;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final deep = Color.lerp(Colors.black, p.deep, 0.30)!;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFF020302), deep, const Color(0xFF020302)],
        ).createShader(rect),
    );
    final w = size.width, h = size.height, r = math.max(w, h);
    void blob(double cx, double cy, double radius, Color c) {
      final o = Offset(cx, cy);
      canvas.drawCircle(
        o,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [c, c.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: o, radius: radius)),
      );
    }

    blob(w * (0.15 + 0.08 * math.cos(t)), h * (0.10 + 0.05 * math.sin(t)), r * 0.55,
        p.primary.withValues(alpha: 0.26));
    blob(w * (0.90 + 0.06 * math.sin(t * 2)), h * (0.45 + 0.08 * math.cos(t)), r * 0.55,
        p.glow.withValues(alpha: 0.10));
    blob(w * (0.30 + 0.10 * math.sin(t)), h * (0.95 + 0.04 * math.cos(t * 2)), r * 0.6,
        p.deep.withValues(alpha: 0.9));
    blob(w * 0.6, h * 0.25, r * 0.35, Colors.white.withValues(alpha: 0.04));
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => old.t != t || old.p != p;
}

/// Dark glass theme for the whole app.
ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: Xb.green,
    onPrimary: Colors.white,
    primaryContainer: Color(0xFF0B4F0B),
    onPrimaryContainer: Colors.white,
    secondary: Xb.greenBright,
    onSecondary: Colors.black,
    surface: Color(0xFF101411),
    onSurface: Xb.text,
    onSurfaceVariant: Xb.textDim,
    surfaceContainer: Color(0xF2161A17),
    surfaceContainerHigh: Color(0xF21C211D),
    surfaceContainerHighest: Color(0xF2242A25),
    surfaceContainerLow: Color(0xF2121513),
    outline: Xb.outline,
    outlineVariant: Xb.outline,
    error: Xb.error,
  );
  const text = TextTheme(
    headlineLarge: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, letterSpacing: -0.5),
    headlineMedium: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
    headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
    titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    bodyLarge: TextStyle(fontSize: 16),
    bodyMedium: TextStyle(fontSize: 14),
    bodySmall: TextStyle(fontSize: 12),
    labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
    labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: Colors.transparent,
  );
  OutlineInputBorder field(Color c) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: Xb.text, displayColor: Xb.text),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent),
    cardTheme: const CardThemeData(margin: EdgeInsets.zero, color: Xb.surface, elevation: 0),
    dialogTheme: const DialogThemeData(backgroundColor: Xb.solid),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Xb.surface,
      border: field(Xb.outline),
      enabledBorder: field(Xb.outline),
      focusedBorder: field(Xb.greenBright),
      floatingLabelStyle: const TextStyle(color: Xb.greenBright),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Xb.surfaceHi,
      selectedColor: Xb.green.withValues(alpha: 0.85),
      labelStyle: const TextStyle(color: Xb.text),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Xb.green : null),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Xb.greenGlow,
      linearTrackColor: Xb.surfaceTop,
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Xb.greenBright)),
    navigationBarTheme: const NavigationBarThemeData(backgroundColor: Colors.transparent),
    navigationRailTheme: const NavigationRailThemeData(backgroundColor: Colors.transparent),
    listTileTheme: const ListTileThemeData(iconColor: Xb.greenBright),
    popupMenuTheme: const PopupMenuThemeData(color: Xb.solid),
    snackBarTheme: const SnackBarThemeData(backgroundColor: Color(0xFF1C211D), contentTextStyle: TextStyle(color: Xb.text)),
  );
}
