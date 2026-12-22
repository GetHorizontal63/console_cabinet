import 'dart:ffi';
import 'dart:io' show pid;

import 'package:ffi/ffi.dart';

/// Windows only: puts an emulator's window inside Console Cabinet.
///
/// The emulator keeps its own process and renderer. Its window loses its
/// title bar and border, becomes owned by our window (so it stays on top of
/// it, minimises with it and has no taskbar button of its own), and is moved
/// over the play area. Full screen is the same window, borderless, covering
/// the monitor.
///
/// Unless [showChrome] is on, the emulator's own menu bar, toolbar and status
/// bar are cropped away: the window is made larger than the play area by its
/// chrome and clipped to its render surface, so only the game shows.
class WinDock {
  WinDock._();

  static final _u = DynamicLibrary.open('user32.dll');

  static final _enumWindows = _u.lookupFunction<Int32 Function(Pointer<NativeFunction<_EnumProc>>, IntPtr),
      int Function(Pointer<NativeFunction<_EnumProc>>, int)>('EnumWindows');
  static final _threadPid = _u.lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>),
      int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');
  static final _isVisible = _u.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindowVisible');
  static final _isWindow = _u.lookupFunction<Int32 Function(IntPtr), int Function(int)>('IsWindow');
  static final _getWindow = _u.lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>('GetWindow');
  static final _getLong = _u.lookupFunction<IntPtr Function(IntPtr, Int32), int Function(int, int)>('GetWindowLongPtrW');
  static final _setLong =
      _u.lookupFunction<IntPtr Function(IntPtr, Int32, IntPtr), int Function(int, int, int)>('SetWindowLongPtrW');
  static final _setPos = _u.lookupFunction<Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
      int Function(int, int, int, int, int, int, int)>('SetWindowPos');
  static final _clientToScreen =
      _u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('ClientToScreen');
  static final _getWindowRect =
      _u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetWindowRect');
  static final _monitorFromWindow =
      _u.lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>('MonitorFromWindow');
  static final _monitorInfo =
      _u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetMonitorInfoW');
  static final _className = _u.lookupFunction<Int32 Function(IntPtr, Pointer<Utf16>, Int32),
      int Function(int, Pointer<Utf16>, int)>('GetClassNameW');
  static final _foreground = _u.lookupFunction<Int32 Function(IntPtr), int Function(int)>('SetForegroundWindow');
  static final _showWindow = _u.lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>('ShowWindow');

  static final _enumChildren = _u.lookupFunction<Int32 Function(IntPtr, Pointer<NativeFunction<_EnumProc>>, IntPtr),
      int Function(int, Pointer<NativeFunction<_EnumProc>>, int)>('EnumChildWindows');
  static final _getClientRect =
      _u.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>), int Function(int, Pointer<Int32>)>('GetClientRect');
  static final _setWindowRgn =
      _u.lookupFunction<Int32 Function(IntPtr, IntPtr, Int32), int Function(int, int, int)>('SetWindowRgn');
  static final _createRectRgn = DynamicLibrary.open('gdi32.dll').lookupFunction<
      IntPtr Function(Int32, Int32, Int32, Int32), int Function(int, int, int, int)>('CreateRectRgn');

  static final _postMessage = _u.lookupFunction<Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
      int Function(int, int, int, int)>('PostMessageW');

  static final _getForeground = _u.lookupFunction<IntPtr Function(), int Function()>('GetForegroundWindow');

  static final _asyncKey = _u.lookupFunction<Int16 Function(Int32), int Function(int)>('GetAsyncKeyState');

  static const vkF11 = 0x7A;

  /// True when [vk] went down since the last check, whichever window has focus.
  static bool pressed(int vk) => (_asyncKey(vk) & 1) != 0;

  static const _gwOwner = 4;
  static const _gwlStyle = -16;
  static const _gwlpOwner = -8;
  static const _wsCaption = 0x00C00000;
  static const _wsThickFrame = 0x00040000;
  static const _wsSysMenu = 0x00080000;
  static const _wsMinimize = 0x00020000;
  static const _wsMaximize = 0x00010000;
  static const _wsPopup = 0x80000000;
  static const _swpNoZOrder = 0x0004;
  static const _swpNoActivate = 0x0010;
  static const _swpFrameChanged = 0x0020;
  static const _swpShowWindow = 0x0040;
  static const _swRestore = 9;

  static final List<int> _found = [];

  static int _collect(int hwnd, int _) {
    _found.add(hwnd);
    return 1;
  }

  static List<int> _allWindows() {
    _found.clear();
    _enumWindows(Pointer.fromFunction<_EnumProc>(_collect, 0), 0);
    return List.of(_found);
  }

  static int _pidOf(int hwnd) {
    final out = calloc<Uint32>();
    try {
      _threadPid(hwnd, out);
      return out.value;
    } finally {
      calloc.free(out);
    }
  }

  static String _classOf(int hwnd) {
    final buf = calloc<Uint16>(256).cast<Utf16>();
    try {
      final n = _className(hwnd, buf, 256);
      return n <= 0 ? '' : buf.toDartString(length: n);
    } finally {
      calloc.free(buf);
    }
  }

  static List<int> _children(int hwnd) {
    _found.clear();
    _enumChildren(hwnd, Pointer.fromFunction<_EnumProc>(_collect, 0), 0);
    return List.of(_found);
  }

  /// Client area on screen: the window minus its border and Win32 menu bar.
  static (int, int, int, int)? _clientRect(int hwnd) {
    final r = calloc<Int32>(4);
    try {
      if (_getClientRect(hwnd, r) == 0) return null;
      final w = r[2], h = r[3];
      r[0] = 0;
      r[1] = 0;
      _clientToScreen(hwnd, r);
      return (r[0], r[1], r[0] + w, r[1] + h);
    } finally {
      calloc.free(r);
    }
  }

  /// When true the emulator's menus and toolbars stay visible.
  static bool showChrome = false;

  /// How far the render surface sits inside [hwnd]'s window rect:
  /// (left, top, right, bottom). The surface is the innermost visible child
  /// window covering at least half the client area (Qt, wx and Avalonia
  /// emulators render into one), else the client area itself.
  static (int, int, int, int) _insets(int hwnd) {
    if (showChrome) return (0, 0, 0, 0);
    final win = _rect(hwnd);
    final client = _clientRect(hwnd);
    if (win == null || client == null) return (0, 0, 0, 0);
    final clientArea = (client.$3 - client.$1) * (client.$4 - client.$2);
    if (clientArea <= 0) return (0, 0, 0, 0);
    var surface = client;
    var surfaceArea = clientArea;
    for (final c in _children(hwnd)) {
      if (_isVisible(c) == 0) continue;
      final r = _rect(c);
      if (r == null) continue;
      final area = (r.$3 - r.$1) * (r.$4 - r.$2);
      if (area * 2 < clientArea || area > surfaceArea) continue;
      if (r.$1 < client.$1 || r.$2 < client.$2 || r.$3 > client.$3 || r.$4 > client.$4) continue;
      surface = r;
      surfaceArea = area;
    }
    final l = surface.$1 - win.$1, t = surface.$2 - win.$2;
    final r = win.$3 - surface.$3, b = win.$4 - surface.$4;
    if (l < 0 || t < 0 || r < 0 || b < 0) return (0, 0, 0, 0);
    return (l, t, r, b);
  }

  static final Map<int, (int, int, int, int)> _clipped = {};

  /// Clips [hwnd] to the rectangle inside its chrome; null removes the clip.
  static void _clip(int hwnd, (int, int, int, int) ins, int w, int h) {
    final key = (ins.$1, ins.$2, w, h);
    if (_clipped[hwnd] == key) return;
    _clipped[hwnd] = key;
    final none = ins == (0, 0, 0, 0);
    // The system owns the region once set and frees the old one.
    _setWindowRgn(hwnd, none ? 0 : _createRectRgn(ins.$1, ins.$2, ins.$1 + w, ins.$2 + h), 1);
  }

  static (int, int, int, int)? _rect(int hwnd) {
    final r = calloc<Int32>(4);
    try {
      if (_getWindowRect(hwnd, r) == 0) return null;
      return (r[0], r[1], r[2], r[3]);
    } finally {
      calloc.free(r);
    }
  }

  static int? _app;

  /// Console Cabinet's own top-level window.
  static int? get appWindow {
    final cached = _app;
    if (cached != null && _isWindow(cached) != 0) return cached;
    for (final h in _allWindows()) {
      if (_pidOf(h) != pid || _isVisible(h) == 0 || _getWindow(h, _gwOwner) != 0) continue;
      if (_classOf(h) == 'FLUTTER_RUNNER_WIN32_WINDOW') return _app = h;
    }
    return null;
  }

  /// The game window of process [processId]: its largest visible top-level
  /// window (Qt emulators also keep a hidden or small main window around).
  static int? gameWindow(int processId, {int? known}) {
    if (known != null && _isWindow(known) != 0 && _isVisible(known) != 0) return known;
    int? best;
    var bestArea = 0;
    for (final h in _allWindows()) {
      if (_pidOf(h) != processId || _isVisible(h) == 0) continue;
      final owner = _getWindow(h, _gwOwner);
      if (owner != 0 && owner != appWindow) continue;
      final r = _rect(h);
      if (r == null) continue;
      final area = (r.$3 - r.$1) * (r.$4 - r.$2);
      if (area > bestArea) {
        best = h;
        bestArea = area;
      }
    }
    return bestArea < 200 * 150 ? null : best;
  }

  /// Top-left of our client area on screen, in physical pixels.
  static (int, int) clientOrigin() {
    final app = appWindow;
    if (app == null) return (0, 0);
    final pt = calloc<Int32>(2);
    try {
      _clientToScreen(app, pt);
      return (pt[0], pt[1]);
    } finally {
      calloc.free(pt);
    }
  }

  static final Set<int> _stripped = {};

  /// Borderless and owned by our window, so it rides along with the app.
  static void _adopt(int hwnd) {
    if (_stripped.contains(hwnd)) return;
    final style = _getLong(hwnd, _gwlStyle);
    final bare = (style & ~(_wsCaption | _wsThickFrame | _wsSysMenu | _wsMinimize | _wsMaximize)) | _wsPopup;
    _setLong(hwnd, _gwlStyle, bare);
    final app = appWindow;
    if (app != null) _setLong(hwnd, _gwlpOwner, app);
    _showWindow(hwnd, _swRestore);
    _stripped.add(hwnd);
  }

  static (int, int, int, int)? _last;

  /// Shows the render surface of [hwnd] at (x, y, w, h), its chrome pushed
  /// outside that box and clipped off.
  static void _place(int hwnd, int x, int y, int w, int h) {
    final ins = _insets(hwnd);
    _clip(hwnd, ins, w, h);
    _move(hwnd, x - ins.$1, y - ins.$2, w + ins.$1 + ins.$3, h + ins.$2 + ins.$4);
  }

  static void _move(int hwnd, int x, int y, int w, int h, {bool force = false}) {
    final next = (x, y, w, h);
    final now = _rect(hwnd);
    if (!force && _last == next && now != null && now == (x, y, x + w, y + h)) return;
    _last = next;
    _setPos(hwnd, 0, x, y, w, h, _swpNoZOrder | _swpNoActivate | _swpFrameChanged | _swpShowWindow);
  }

  /// Puts [hwnd] over a rectangle of our window, given in physical pixels
  /// relative to our client area.
  static void dock(int hwnd, int left, int top, int width, int height) {
    _adopt(hwnd);
    final (ox, oy) = clientOrigin();
    _place(hwnd, ox + left, oy + top, width, height);
  }

  /// Borderless over the whole monitor our window is on.
  static void fullscreen(int hwnd) {
    _adopt(hwnd);
    final app = appWindow ?? hwnd;
    final mon = _monitorFromWindow(app, 2);
    final info = calloc<Int32>(10);
    try {
      info[0] = 40;
      if (_monitorInfo(mon, info) == 0) return;
      _place(hwnd, info[1], info[2], info[3] - info[1], info[4] - info[2]);
    } finally {
      calloc.free(info);
    }
  }

  /// Undoes the docking: no owner, no clip. Done before the emulator closes
  /// so its exit (and any "save before quitting?" prompt) isn't tied to us.
  static void release(int hwnd) {
    if (_isWindow(hwnd) == 0) return;
    _setLong(hwnd, _gwlpOwner, 0);
    _setWindowRgn(hwnd, 0, 1);
    _clipped.remove(hwnd);
    _stripped.remove(hwnd);
  }

  /// Asks every window of [processId] to close, as clicking its X would,
  /// so the emulator saves memory cards and settings on the way out.
  /// Returns false when it has no window to ask.
  static bool askToClose(int processId) {
    var asked = false;
    for (final h in _allWindows()) {
      if (_pidOf(h) != processId || _isVisible(h) == 0) continue;
      _postMessage(h, _wmClose, 0, 0);
      asked = true;
    }
    return asked;
  }

  static const _wmClose = 0x0010;

  /// Process id of whatever window is in front.
  static int get foregroundPid {
    final h = _getForeground();
    return h == 0 ? 0 : _pidOf(h);
  }

  /// Console Cabinet (or a window it owns) is the window in front.
  static bool get appInFront => foregroundPid == pid;

  /// Hides [hwnd] (the in-game menu shows where the game was).
  static void hide(int hwnd) {
    if (_isWindow(hwnd) != 0) _showWindow(hwnd, _swHide);
  }

  /// Shows [hwnd] again; the next dock or fullscreen call puts it back.
  static void show(int hwnd) {
    if (_isWindow(hwnd) != 0) _showWindow(hwnd, _swShowNoActivate);
    reset();
  }

  static const _swHide = 0;
  static const _swShowNoActivate = 4;

  /// Gives the emulator keyboard and controller focus.
  static void focus(int hwnd) => _foreground(hwnd);

  /// Forget cached placement, e.g. after switching modes.
  static void reset() {
    _last = null;
    _clipped.clear();
  }

  /// Hands focus back to Console Cabinet.
  static void focusApp() {
    final app = appWindow;
    if (app != null) _foreground(app);
  }
}

typedef _EnumProc = Int32 Function(IntPtr hwnd, IntPtr lParam);
