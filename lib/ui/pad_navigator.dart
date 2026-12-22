import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../services/pad_input.dart';
import '../services/win_dock.dart';
import 'theme.dart';

/// X on the pad: the focused item's second action (a game's page instead of
/// playing it, a console's tick box). Widgets opt in with [Actions].
class PadSecondaryIntent extends Intent {
  const PadSecondaryIntent();
}

/// Drives the app from a game controller, ES-DE style, and draws the focus
/// highlight while the pad (or the keyboard) is in use.
///
/// D-pad / left stick: move focus. A: press. B: back. X: second action.
/// LB / RB: previous / next main tab. Start: search.
///
/// The highlight is an accent frame drawn over whatever has focus, so every
/// button, tab and tile shows it without each one drawing its own. A mouse
/// click or touch hides it until the pad is used again.
class PadNavigator extends StatefulWidget {
  const PadNavigator({super.key, required this.navigatorKey, required this.child});
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  /// Set by the main screen: LB (-1) and RB (+1) switch its tabs.
  static void Function(int step)? onShoulder;

  /// Set by the main screen: Start opens search.
  static VoidCallback? onStart;

  /// Whether the focus highlight shows.
  static final active = ValueNotifier<bool>(false);

  @override
  State<PadNavigator> createState() => _PadNavigatorState();
}

class _PadNavigatorState extends State<PadNavigator> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Rect? _ring;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _track());
    PadInput.instance
      ..onActivity = _woke
      ..push(_handle)
      ..start();
    HardwareKeyboard.instance.addHandler(_onKey);
    PadNavigator.active.addListener(_activeChanged);
  }

  @override
  void dispose() {
    PadInput.instance.remove(_handle);
    HardwareKeyboard.instance.removeHandler(_onKey);
    PadNavigator.active.removeListener(_activeChanged);
    _ticker.dispose();
    super.dispose();
  }

  void _woke() => PadNavigator.active.value = true;

  /// Arrow keys and Tab count as "not the mouse" too.
  bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent &&
        (e.logicalKey == LogicalKeyboardKey.tab ||
            e.logicalKey == LogicalKeyboardKey.arrowUp ||
            e.logicalKey == LogicalKeyboardKey.arrowDown ||
            e.logicalKey == LogicalKeyboardKey.arrowLeft ||
            e.logicalKey == LogicalKeyboardKey.arrowRight)) {
      PadNavigator.active.value = true;
    }
    return false;
  }

  void _activeChanged() {
    if (PadNavigator.active.value) {
      if (!_ticker.isActive) _ticker.start();
    } else {
      _ticker.stop();
      if (_ring != null) setState(() => _ring = null);
    }
  }

  /// Follows the focused widget every frame (it moves when lists scroll).
  void _track() {
    final f = FocusManager.instance.primaryFocus;
    Rect? r;
    if (f != null && f is! FocusScopeNode && f.context != null && f.context!.mounted) {
      final size = MediaQuery.sizeOf(context);
      final rect = f.rect;
      final huge = rect.width >= size.width * 0.9 && rect.height >= size.height * 0.9;
      if (!rect.isEmpty && !huge && rect.isFinite) r = rect;
    }
    if (r != _ring) setState(() => _ring = r);
  }

  /// Our window is the one in front (Windows reads the pad even when another
  /// app has focus; leave that app alone).
  bool get _appInFront => !Platform.isWindows || WinDock.appInFront;

  bool _handle(PadButton b) {
    if (!_appInFront) return false;
    PadNavigator.active.value = true;
    final nav = widget.navigatorKey.currentState;
    switch (b) {
      case PadButton.up:
        _move(TraversalDirection.up);
      case PadButton.down:
        _move(TraversalDirection.down);
      case PadButton.left:
        _move(TraversalDirection.left);
      case PadButton.right:
        _move(TraversalDirection.right);
      case PadButton.a:
        _invoke(const ActivateIntent());
      case PadButton.x:
        _invoke(const PadSecondaryIntent());
      case PadButton.b:
        nav?.maybePop();
      case PadButton.lb:
        PadNavigator.onShoulder?.call(-1);
      case PadButton.rb:
        PadNavigator.onShoulder?.call(1);
      case PadButton.start:
        PadNavigator.onStart?.call();
      case PadButton.y:
      case PadButton.back:
        return false;
    }
    return true;
  }

  /// The focus scope of the screen on top (the page or dialog showing).
  FocusScopeNode? get _scope {
    final f = FocusManager.instance.primaryFocus;
    if (f is FocusScopeNode) return f;
    return f?.nearestScope;
  }

  void _move(TraversalDirection dir) {
    final f = FocusManager.instance.primaryFocus;
    if (f == null || f is FocusScopeNode || f.context == null) {
      // Nothing focused yet: start at the first thing on the screen.
      final scope = _scope;
      if (scope != null) {
        scope.nextFocus();
        return;
      }
      final overlay = widget.navigatorKey.currentState?.overlay;
      if (overlay != null) FocusScope.of(overlay.context).nextFocus();
      return;
    }
    if (!f.focusInDirection(dir)) {
      // At an edge sideways: carry on in reading order, so rows wrap.
      if (dir == TraversalDirection.right) f.nextFocus();
      if (dir == TraversalDirection.left) f.previousFocus();
    }
  }

  void _invoke(Intent intent) {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || !ctx.mounted) return;
    Actions.maybeInvoke(ctx, intent);
  }

  @override
  Widget build(BuildContext context) => Listener(
        // Any click or touch: back to mouse/touch mode, no highlight.
        onPointerDown: (_) => PadNavigator.active.value = false,
        behavior: HitTestBehavior.translucent,
        child: Stack(fit: StackFit.expand, children: [
          widget.child,
          if (_ring case final r?)
            Positioned.fromRect(
              rect: r.inflate(3),
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Cc.accent, width: 2),
                    boxShadow: Cc.glow(0.5, 16),
                  ),
                ),
              ),
            ),
        ]),
      );
}
