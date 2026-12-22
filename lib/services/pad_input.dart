import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

/// Buttons Console Cabinet reacts to, named for an Xbox-style pad.
/// [back] is View/Select, [start] is Menu/Start.
enum PadButton { up, down, left, right, a, b, x, y, lb, rb, back, start }

/// Returns true when it used the button, which stops it going further.
typedef PadHandler = bool Function(PadButton button);

/// Game controller input for the app itself (not for games: emulators read
/// the pad on their own).
///
/// Windows: XInput is polled directly, so Xbox-style pads work even while a
/// docked emulator has focus (the play screen uses that for its menu).
/// Android: pads arrive as key events; the D-pad and A already move focus
/// and press through Flutter's own shortcuts, so only the other buttons are
/// taken here.
///
/// Presses go to the most recently added handler first: the play screen's
/// handler sits above the app-wide navigator while a game runs.
class PadInput {
  PadInput._();
  static final instance = PadInput._();

  final List<PadHandler> _handlers = [];
  final Set<PadButton> _held = {};
  Timer? _poll;
  bool _started = false;

  /// Android: called for presses Flutter handles itself (D-pad, A), so the
  /// UI can show focus. Handlers that take a press show it themselves.
  void Function()? onActivity;

  bool isHeld(PadButton b) => _held.contains(b);

  void push(PadHandler h) => _handlers.add(h);
  void remove(PadHandler h) => _handlers.remove(h);

  void start() {
    if (_started) return;
    _started = true;
    if (Platform.isWindows) {
      if (_XInput.load()) _poll = Timer.periodic(const Duration(milliseconds: 16), (_) => _tickWindows());
    } else {
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  void dispose() {
    _poll?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
  }

  void _dispatch(PadButton b) {
    for (final h in _handlers.reversed.toList()) {
      if (h(b)) return;
    }
  }

  // ---------------------------------------------------------------- Android

  static final _androidKeys = {
    LogicalKeyboardKey.gameButtonB: PadButton.b,
    LogicalKeyboardKey.gameButtonX: PadButton.x,
    LogicalKeyboardKey.gameButtonY: PadButton.y,
    LogicalKeyboardKey.gameButtonLeft1: PadButton.lb,
    LogicalKeyboardKey.gameButtonRight1: PadButton.rb,
    LogicalKeyboardKey.gameButtonStart: PadButton.start,
    LogicalKeyboardKey.gameButtonSelect: PadButton.back,
  };

  static final _focusKeys = {
    LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.gameButtonA, LogicalKeyboardKey.select,
  };

  bool _onKey(KeyEvent e) {
    final b = _androidKeys[e.logicalKey];
    if (e is KeyUpEvent) {
      if (b != null) _held.remove(b);
      return false;
    }
    if (_focusKeys.contains(e.logicalKey)) {
      onActivity?.call();
      return false; // Flutter's shortcuts move focus and press.
    }
    if (b == null) return false;
    _held.add(b);
    if (e is KeyDownEvent) _dispatch(b);
    return true;
  }

  // ---------------------------------------------------------------- Windows

  static const _bits = {
    PadButton.up: 0x0001, PadButton.down: 0x0002, PadButton.left: 0x0004, PadButton.right: 0x0008,
    PadButton.start: 0x0010, PadButton.back: 0x0020, PadButton.lb: 0x0100, PadButton.rb: 0x0200,
    PadButton.a: 0x1000, PadButton.b: 0x2000, PadButton.x: 0x4000, PadButton.y: 0x8000,
  };
  static const _dirs = {PadButton.up, PadButton.down, PadButton.left, PadButton.right};
  static const _stick = 16000;

  final _connected = List<bool>.filled(4, false);
  int _ticks = 0;
  final Map<PadButton, int> _downAt = {};
  final Map<PadButton, int> _lastRepeat = {};

  void _tickWindows() {
    _ticks++;
    final now = DateTime.now().millisecondsSinceEpoch;
    final down = <PadButton>{};
    for (var i = 0; i < 4; i++) {
      // Asking an empty slot is slow in XInput; look for new pads every 2 s.
      if (!_connected[i] && _ticks % 125 != 1) continue;
      final st = _XInput.read(i);
      _connected[i] = st != null;
      if (st == null) continue;
      final (buttons, lx, ly) = st;
      for (final MapEntry(key: b, value: bit) in _bits.entries) {
        if (buttons & bit != 0) down.add(b);
      }
      if (lx < -_stick) down.add(PadButton.left);
      if (lx > _stick) down.add(PadButton.right);
      if (ly > _stick) down.add(PadButton.up);
      if (ly < -_stick) down.add(PadButton.down);
    }
    for (final b in down) {
      if (!_held.contains(b)) {
        _held.add(b);
        _downAt[b] = now;
        _lastRepeat[b] = now;
        _dispatch(b);
      } else if (_dirs.contains(b) && now - _downAt[b]! > 420 && now - _lastRepeat[b]! > 110) {
        // Held direction: keep moving, like a held arrow key.
        _lastRepeat[b] = now;
        _dispatch(b);
      }
    }
    _held.removeWhere((b) => !down.contains(b));
  }
}

/// XInput through FFI: XInputGetState from xinput1_4 (Windows 8+), else the
/// older xinput9_1_0 that every Windows ships.
class _XInput {
  static int Function(int, Pointer<Uint8>)? _get;
  static Pointer<Uint8>? _buf;

  static bool load() {
    for (final name in ['xinput1_4.dll', 'xinput9_1_0.dll', 'xinput1_3.dll']) {
      try {
        final lib = DynamicLibrary.open(name);
        _get = lib.lookupFunction<Uint32 Function(Uint32, Pointer<Uint8>), int Function(int, Pointer<Uint8>)>(
            'XInputGetState');
        _buf = calloc<Uint8>(16);
        return true;
      } catch (_) {
        // Try the next one.
      }
    }
    return false;
  }

  /// (buttons, left stick x, left stick y), or null when no pad is there.
  /// XINPUT_STATE: DWORD packet; WORD buttons; BYTE lt, rt; SHORT lx, ly, rx, ry.
  static (int, int, int)? read(int user) {
    final get = _get, buf = _buf;
    if (get == null || buf == null) return null;
    if (get(user, buf) != 0) return null;
    final buttons = buf.cast<Uint16>()[2];
    final shorts = buf.cast<Int16>();
    return (buttons, shorts[4], shorts[5]);
  }
}
