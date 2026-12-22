import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The ten accent colours. Each has a dark-mode and a light-mode pair:
/// [darkAccent]/[darkSecond] on black, [lightAccent]/[lightSecond] on paper.
enum Colorway {
  red('Red', Color(0xFFE01747), Color(0xFFE21472), Color(0xFFC8123F), Color(0xFFB0105C)),
  yellow('Yellow', Color(0xFFF2C230), Color(0xFFFFE07A), Color(0xFF9A7400), Color(0xFF7A5C00)),
  green('Green', Color(0xFF2BD46B), Color(0xFF8AF0B2), Color(0xFF11804A), Color(0xFF0B6A3B)),
  orange('Orange', Color(0xFFFF6A1F), Color(0xFFFFA05C), Color(0xFFC94A00), Color(0xFFA23C00)),
  blue('Blue', Color(0xFF3D7BFF), Color(0xFF8FB4FF), Color(0xFF1F55D6), Color(0xFF1844AE)),
  purple('Purple', Color(0xFF9B4DFF), Color(0xFFC99BFF), Color(0xFF7429DB), Color(0xFF5E1FB5)),
  pink('Pink', Color(0xFFFF4FAE), Color(0xFFFF9AD0), Color(0xFFCC1477), Color(0xFFA80F62)),
  silver('Silver', Color(0xFFC9CED6), Color(0xFFFFFFFF), Color(0xFF5E6672), Color(0xFF454C57)),
  bronze('Bronze', Color(0xFFCD8A4E), Color(0xFFE8B489), Color(0xFF965A24), Color(0xFF7A4819)),
  gold('Gold', Color(0xFFD9B442), Color(0xFFF3DC8A), Color(0xFF957414), Color(0xFF7A5F0F));

  const Colorway(this.label, this.darkAccent, this.darkSecond, this.lightAccent, this.lightSecond);
  final String label;
  final Color darkAccent;
  final Color darkSecond;
  final Color lightAccent;
  final Color lightSecond;

  Color accentFor(Brightness b) => b == Brightness.dark ? darkAccent : lightAccent;
  Color secondFor(Brightness b) => b == Brightness.dark ? darkSecond : lightSecond;

  static Colorway byName(String? name) => values.where((c) => c.name == name).firstOrNull ?? red;
}

enum AppearanceMode {
  dark('Dark'),
  light('Light'),
  system('Match system');

  const AppearanceMode(this.label);
  final String label;

  static AppearanceMode byName(String? name) => values.where((m) => m.name == name).firstOrNull ?? dark;
}

/// Black or white text, whichever reads better on [c] (WCAG contrast).
Color readableOn(Color c) {
  final l = c.computeLuminance();
  final white = 1.05 / (l + 0.05);
  final black = (l + 0.05) / 0.05;
  return white >= black ? const Color(0xFFFFFFFF) : const Color(0xFF000000);
}

/// The live palette. Values change with the colourway and dark/light mode,
/// so nothing that reads them may be `const`.
class Cc {
  static Brightness brightness = Brightness.dark;
  static bool get dark => brightness == Brightness.dark;

  /// Page background: black, or warm paper in light mode.
  static Color bg = const Color(0xFF000000);

  /// Soft highlight in the radial wash behind each page.
  static Color glowTop = const Color(0xFF2B2B30);

  /// Solid surface for dialogs and menus.
  static Color ink = const Color(0xFF0B0B0D);

  /// Panel fill: near-black glass.
  static Color panel = const Color(0xEB0F0F11);
  static Color raised = const Color(0xFF18181B);

  /// Hairlines: [line] for borders, [lineFaint] for grid guides.
  static Color line = const Color(0x2EFFFFFF);
  static Color lineFaint = const Color(0x17FFFFFF);

  static Color accent = Colorway.red.darkAccent;
  static Color accentHot = const Color(0xFFF2295A);

  /// The second title line colour (magenta for the red colourway).
  static Color second = Colorway.red.darkSecond;
  static Color onAccent = const Color(0xFFFFFFFF);

  /// Headline colour: pure white, or near-black in light mode.
  static Color fg = const Color(0xFFFFFFFF);
  static Color text = const Color(0xFFF1F1F2);

  /// Body copy.
  static Color body = const Color(0xFFC9C9CE);
  static Color dim = const Color(0xFFA2A2A8);

  /// Unselected tabs and quiet notes.
  static Color mute = const Color(0xFF85858B);
  static Color faint = const Color(0xFF66666C);
  static Color warn = const Color(0xFFFFB648);
  static Color error = const Color(0xFFFF5C6C);

  static void apply(Colorway w, Brightness b) {
    brightness = b;
    accent = w.accentFor(b);
    second = w.secondFor(b);
    onAccent = readableOn(accent);
    if (b == Brightness.dark) {
      bg = const Color(0xFF000000);
      glowTop = const Color(0xFF2B2B30);
      ink = const Color(0xFF0B0B0D);
      panel = const Color(0xEB0F0F11);
      raised = const Color(0xFF18181B);
      line = const Color(0x2EFFFFFF);
      lineFaint = const Color(0x17FFFFFF);
      fg = const Color(0xFFFFFFFF);
      text = const Color(0xFFF1F1F2);
      body = const Color(0xFFC9C9CE);
      dim = const Color(0xFFA2A2A8);
      mute = const Color(0xFF85858B);
      faint = const Color(0xFF66666C);
      warn = const Color(0xFFFFB648);
      error = const Color(0xFFFF5C6C);
      accentHot = Color.lerp(accent, const Color(0xFFFFFFFF), 0.12)!;
    } else {
      bg = const Color(0xFFF2F2EF);
      glowTop = const Color(0xFFFFFFFF);
      ink = const Color(0xFFFFFFFF);
      panel = const Color(0xF2FFFFFF);
      raised = const Color(0xFFE4E4E0);
      line = const Color(0x2E000000);
      lineFaint = const Color(0x1A000000);
      fg = const Color(0xFF0B0B0D);
      text = const Color(0xFF16161A);
      body = const Color(0xFF4A4A50);
      dim = const Color(0xFF5A5A60);
      mute = const Color(0xFF75757B);
      faint = const Color(0xFF8E8E94);
      warn = const Color(0xFF9A6200);
      error = const Color(0xFFC62828);
      accentHot = Color.lerp(accent, const Color(0xFF000000), 0.12)!;
    }
  }

  /// [fg] at an alpha: the design's rgba(255,255,255,a) hairlines and rules.
  static Color fgA(double a) => fg.withValues(alpha: a);

  /// The accent glow behind active tabs, hot cards and main buttons.
  static List<BoxShadow> glow([double alpha = 0.5, double blur = 28]) =>
      [BoxShadow(color: accent.withValues(alpha: dark ? alpha : alpha * 0.7), blurRadius: blur)];

  /// [accent] faded into [bg] by [t] (0 = bg, 1 = accent): portrait columns.
  static Color accentInto(double t) => Color.lerp(bg, accent, t)!;
}

/// Current colourway and mode. Changing either repaints the whole app.
class AppearanceController extends ChangeNotifier {
  AppearanceController._();
  static final instance = AppearanceController._();

  Colorway colorway = Colorway.red;
  AppearanceMode mode = AppearanceMode.dark;

  Brightness get brightness => switch (mode) {
        AppearanceMode.dark => Brightness.dark,
        AppearanceMode.light => Brightness.light,
        AppearanceMode.system => WidgetsBinding.instance.platformDispatcher.platformBrightness,
      };

  void set({Colorway? colorway, AppearanceMode? mode}) {
    this.colorway = colorway ?? this.colorway;
    this.mode = mode ?? this.mode;
    Cc.apply(this.colorway, brightness);
    notifyListeners();
  }

  /// The system switched between light and dark.
  void platformChanged() {
    if (mode == AppearanceMode.system) set();
  }
}

/// Montserrat in the cuts the design uses: heavy titles, wide-tracked kickers,
/// bold uppercase labels, regular body copy. Callers upper-case the text.
class CcType {
  static TextStyle _m(double size, FontWeight w, {double spacing = 0, required Color color, double? height}) =>
      GoogleFonts.montserrat(fontSize: size, fontWeight: w, letterSpacing: spacing, color: color, height: height)
          // Split extra line height evenly above and below the glyphs, so text
          // sits in the middle of its box: next to icons and dots, in buttons,
          // and with the same gap above as below.
          .copyWith(leadingDistribution: TextLeadingDistribution.even);

  /// Heavy page and section titles.
  static TextStyle display(double size, {Color? color, double spacing = 0.05}) =>
      _m(size, FontWeight.w800, spacing: size * spacing, color: color ?? Cc.fg, height: 1.08);

  /// Bold titles that are not upper-cased.
  static TextStyle title(double size, {Color? color}) =>
      _m(size, FontWeight.w700, spacing: size * 0.01, color: color ?? Cc.fg, height: 1.2);

  /// The wide-tracked line above a title.
  static TextStyle kicker(double size, {Color? color, FontWeight weight = FontWeight.w500, double? height}) =>
      _m(size, weight, spacing: size * 0.42, color: color ?? Cc.text, height: height);

  /// Navigation, button and tag labels.
  static TextStyle label(double size, {Color? color, double? spacing}) =>
      _m(size, FontWeight.w700, spacing: spacing ?? size * 0.08, color: color ?? Cc.text);

  static TextStyle body(double size, {Color? color}) =>
      _m(size, FontWeight.w400, color: color ?? Cc.body, height: 1.6);

  /// Tiny catalogue codes in the margins of the grid.
  static TextStyle code({Color? color}) => _m(8.5, FontWeight.w500, spacing: 1.2, color: color ?? Cc.faint);
}

/// A framed panel: [Cc.panel] behind a hairline. [edge] adds the accent left rule.
class Plate extends StatelessWidget {
  const Plate({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.edge = false,
    this.onTap,
    this.fill,
    this.border,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool edge;
  final VoidCallback? onTap;
  final Color? fill;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final side = BorderSide(color: border ?? Cc.lineFaint);
    Widget body = Padding(padding: padding, child: child);
    if (onTap != null) {
      body = Material(type: MaterialType.transparency, child: InkWell(onTap: onTap, child: body));
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: fill ?? Cc.panel,
        border: Border(
          top: side,
          right: side,
          bottom: side,
          left: edge ? BorderSide(color: Cc.accent, width: 2) : side,
        ),
      ),
      child: body,
    );
  }
}

/// The page behind everything: [Cc.bg] with one soft radial highlight.
class GridBackground extends StatelessWidget {
  const GridBackground({super.key, this.center = const Alignment(0.3, -0.6)});
  final Alignment center;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Cc.bg,
          gradient: RadialGradient(
            center: center,
            radius: 1.1,
            colors: [Color.lerp(Cc.bg, Cc.glowTop, 0.75)!, Cc.bg],
            stops: const [0, 0.65],
          ),
        ),
        child: const SizedBox.expand(),
      );
}

/// Thin structural guide lines across a page, as in the concept's grid.
/// [xs] are fractions of the width, [ys] are offsets in pixels from the top.
class GuideLines extends StatelessWidget {
  const GuideLines({super.key, this.xs = const [], this.ys = const [], this.height});
  final List<double> xs;
  final List<double> ys;

  /// Vertical lines stop here; null runs them the whole height.
  final double? height;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(size: Size.infinite, painter: _GuidePainter(xs, ys, height, Cc.lineFaint)),
      );
}

class _GuidePainter extends CustomPainter {
  _GuidePainter(this.xs, this.ys, this.h, this.color);
  final List<double> xs;
  final List<double> ys;
  final double? h;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    final bottom = math.min(h ?? size.height, size.height);
    for (final x in xs) {
      final dx = (size.width * x).roundToDouble() + 0.5;
      canvas.drawLine(Offset(dx, 0), Offset(dx, bottom), p);
    }
    for (final y in ys) {
      canvas.drawLine(Offset(0, y + 0.5), Offset(size.width, y + 0.5), p);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) =>
      old.color != color || old.h != h || old.xs.join() != xs.join() || old.ys.join() != ys.join();
}

/// Square-cornered theme for the whole app, built from the live [Cc] palette.
ThemeData buildTheme() {
  final scheme = ColorScheme(
    brightness: Cc.brightness,
    primary: Cc.accent,
    onPrimary: Cc.onAccent,
    primaryContainer: Cc.accentInto(0.35),
    onPrimaryContainer: Cc.fg,
    secondary: Cc.second,
    onSecondary: readableOn(Cc.second),
    tertiary: Cc.warn,
    onTertiary: Cc.bg,
    error: Cc.error,
    onError: Cc.bg,
    surface: Cc.ink,
    onSurface: Cc.text,
    onSurfaceVariant: Cc.dim,
    surfaceContainerLowest: Cc.bg,
    surfaceContainerLow: Cc.ink,
    surfaceContainer: Cc.ink,
    surfaceContainerHigh: Cc.raised,
    surfaceContainerHighest: Cc.raised,
    outline: Cc.line,
    outlineVariant: Cc.lineFaint,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Cc.brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: Cc.ink,
  );
  const square = RoundedRectangleBorder();
  final framed = RoundedRectangleBorder(side: BorderSide(color: Cc.line));
  OutlineInputBorder field(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: c, width: w));
  bool on(Set<WidgetState> s) => s.contains(WidgetState.selected);

  return base.copyWith(
    textTheme: GoogleFonts.montserratTextTheme(base.textTheme).apply(bodyColor: Cc.text, displayColor: Cc.fg),
    highlightColor: Cc.accent.withValues(alpha: 0.12),
    splashColor: Cc.accent.withValues(alpha: 0.18),
    hoverColor: Cc.accent.withValues(alpha: 0.08),
    focusColor: Cc.accent.withValues(alpha: 0.22),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Cc.fg,
      elevation: 0,
    ),
    cardTheme: CardThemeData(margin: EdgeInsets.zero, color: Cc.panel, elevation: 0, shape: framed),
    dialogTheme: DialogThemeData(
      backgroundColor: Cc.ink,
      surfaceTintColor: Colors.transparent,
      shape: framed,
      titleTextStyle: CcType.display(20),
      contentTextStyle: CcType.body(13),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Cc.bg.withValues(alpha: 0.7),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: field(Cc.fgA(0.18)),
      enabledBorder: field(Cc.fgA(0.18)),
      focusedBorder: field(Cc.accent, 1.5),
      disabledBorder: field(Cc.lineFaint),
      labelStyle: CcType.label(11, color: Cc.dim),
      floatingLabelStyle: CcType.label(11, color: Cc.accent),
      hintStyle: CcType.body(13, color: Cc.faint),
      helperStyle: CcType.body(11, color: Cc.faint),
      prefixIconColor: Cc.dim,
      suffixIconColor: Cc.dim,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Cc.accent,
      selectionColor: Cc.accent.withValues(alpha: 0.35),
      selectionHandleColor: Cc.accent,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.transparent,
      selectedColor: Cc.accent,
      labelStyle: CcType.label(11),
      side: BorderSide(color: Cc.line),
      shape: square,
      showCheckmark: false,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.accent : Cc.raised),
      thumbColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.onAccent : Cc.dim),
      trackOutlineColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.accent : Cc.line),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: square,
      side: BorderSide(color: Cc.dim),
      fillColor: WidgetStateProperty.resolveWith((s) => on(s) ? Cc.accent : Colors.transparent),
      checkColor: WidgetStatePropertyAll(Cc.onAccent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: Cc.accent,
      linearTrackColor: Cc.fgA(0.25),
      circularTrackColor: Colors.transparent,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Cc.fg,
        shape: square,
        textStyle: CcType.label(11, spacing: 1.8),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Cc.text, shape: square)),
    popupMenuTheme: PopupMenuThemeData(
      color: Cc.ink,
      shape: framed,
      textStyle: CcType.label(12, color: Cc.text),
      labelTextStyle: WidgetStatePropertyAll(CcType.label(12, color: Cc.text)),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Cc.raised,
      contentTextStyle: CcType.body(13, color: Cc.text),
      shape: Border(left: BorderSide(color: Cc.accent, width: 3)),
      behavior: SnackBarBehavior.floating,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: Cc.raised, border: Border.fromBorderSide(BorderSide(color: Cc.line))),
      textStyle: CcType.label(11, color: Cc.text),
    ),
    dividerTheme: DividerThemeData(color: Cc.lineFaint, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(iconColor: Cc.dim, textColor: Cc.text),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(Cc.line),
      radius: Radius.zero,
    ),
  );
}

/// [Text] for letter-spaced styles. Flutter adds the letter spacing after
/// every glyph, the last one included, so a tracked label carries a trailing
/// gap: centred labels sit left of centre and right-aligned ones stop short
/// of the edge. This drops the spacing after the last character.
class TrackedText extends StatelessWidget {
  const TrackedText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
  });

  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;

  @override
  Widget build(BuildContext context) {
    final spacing = style?.letterSpacing ?? 0;
    if (spacing == 0 || data.length < 2) {
      return Text(data, style: style, maxLines: maxLines, overflow: overflow, textAlign: textAlign, softWrap: softWrap);
    }
    // Keep a surrogate pair (emoji) together as the last character.
    final cut = data.length - (data.length >= 2 && (data.codeUnitAt(data.length - 1) & 0xFC00) == 0xDC00 ? 2 : 1);
    return Text.rich(
      TextSpan(text: data.substring(0, cut), children: [
        TextSpan(text: data.substring(cut), style: const TextStyle(letterSpacing: 0)),
      ]),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
    );
  }
}
