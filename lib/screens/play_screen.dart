import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/game_launcher.dart';
import '../services/win_dock.dart';
import '../ui/cc_widgets.dart';
import '../ui/romm_widgets.dart';
import '../ui/theme.dart';

/// Windows: the game runs inside Console Cabinet.
///
/// Windowed: the game takes 78% of the window's area at the console's shape,
/// centred with the title above and controls below. On wide monitors
/// (21:9 and up) the game sits to the left and the details and controls run
/// down the right. Full screen: the emulator covers the monitor, borderless.
/// F11 switches between the two, even while the game has focus.
/// The emulator's menu bar, toolbar and status bar are cropped off unless
/// the player asks for them (to reach save states or emulator settings).
class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key, required this.game});
  final RunningGame game;

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  final _box = GlobalKey();
  Timer? _timer;
  int? _hwnd;
  bool _exited = false;
  bool _full = false;
  int _seconds = 0;

  static const _share = 0.78;

  /// Display shape (width / height) per console.
  static const _aspect = {
    'wiiu': 16 / 9, 'switch': 16 / 9, 'switch-2': 16 / 9, 'ps3': 16 / 9, 'xbox360': 16 / 9,
    'psvita': 16 / 9, 'psp': 16 / 9, 'gba': 3 / 2, 'gb': 10 / 9, 'gbc': 10 / 9, 'gamegear': 10 / 9,
    'nds': 2 / 3, 'n3ds': 5 / 6,
  };

  double get _ratio => _aspect[widget.game.console.id] ?? 4 / 3;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _full = context.services.settings.playFullscreen;
    WinDock.showChrome = false;
    WinDock.pressed(WinDock.vkF11); // clear a stale press
    widget.game.process.exitCode.then((_) {
      _exited = true;
      _timer?.cancel();
      WinDock.focusApp();
      if (mounted) Navigator.of(context).maybePop();
    });
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_exited) widget.game.process.kill();
    WinDock.showChrome = false;
    WinDock.reset();
    WinDock.focusApp();
    super.dispose();
  }

  void _tick() {
    if (!mounted || _exited) return;
    final secs = DateTime.now().difference(widget.game.startedAt).inSeconds;
    if (secs != _seconds) setState(() => _seconds = secs);
    if (WinDock.pressed(WinDock.vkF11)) _setFull(!_full);

    final firstSight = _hwnd == null;
    final h = WinDock.gameWindow(widget.game.process.pid, known: _hwnd);
    if (h == null) return;
    if (_hwnd != h) {
      _hwnd = h;
      WinDock.reset();
      setState(() {});
    }
    if (_full) {
      WinDock.fullscreen(h);
    } else {
      final box = _box.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return;
      final dpr = MediaQuery.devicePixelRatioOf(context);
      final o = box.localToGlobal(Offset.zero);
      WinDock.dock(h, (o.dx * dpr).round(), (o.dy * dpr).round(), (box.size.width * dpr).round(),
          (box.size.height * dpr).round());
    }
    if (firstSight) WinDock.focus(h);
  }

  void _setFull(bool v) {
    if (v == _full) return;
    setState(() => _full = v);
    WinDock.reset();
    context.services.settings.setPlayFullscreen(v);
    final h = _hwnd;
    if (h != null) WinDock.focus(h);
  }

  void _setChrome(bool v) {
    if (v == WinDock.showChrome) return;
    setState(() => WinDock.showChrome = v);
    WinDock.reset();
    final h = _hwnd;
    if (h != null) WinDock.focus(h);
  }

  void _stop() {
    if (_exited) {
      Navigator.of(context).maybePop();
      return;
    }
    widget.game.process.kill();
  }

  String get _elapsed {
    final h = _seconds ~/ 3600, m = (_seconds % 3600) ~/ 60, s = _seconds % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  }

  /// The play box: 78% of the window's area at the console's shape, shrunk
  /// to fit what's left after the surrounding UI.
  Size _boxSize(double w, double h, double maxW, double maxH) {
    final r = _ratio;
    var bw = math.sqrt(_share * w * h * r);
    var bh = bw / r;
    final fit = math.min(1.0, math.min(maxW / bw, maxH / bh));
    bw *= fit;
    bh *= fit;
    return Size(bw, bh);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _exited,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _stop();
      },
      child: Scaffold(
        backgroundColor: Cc.bg,
        body: Stack(children: [
          const Positioned.fill(child: GridBackground()),
          Positioned.fill(
            child: SafeArea(
              child: LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth, h = c.maxHeight;
                return w / h >= 1.9 ? _wide(w, h) : _normal(w, h);
              }),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _normal(double w, double h) {
    const pad = 24.0, header = 70.0, strip = 76.0;
    final size = _boxSize(w, h, w - pad * 2, h - header - strip - pad);
    return Column(children: [
      SizedBox(
        height: header,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: pad),
          child: Row(children: [
            Expanded(child: _titleBlock()),
            Text(_elapsed, style: CcType.kicker(13, color: Cc.dim)),
          ]),
        ),
      ),
      Expanded(child: Center(child: _screen(size))),
      SizedBox(
        height: strip,
        child: Center(
          child: SizedBox(
            width: math.max(size.width, 620),
            child: Row(children: [
              Expanded(child: _emuLine()),
              ..._controls(),
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _wide(double w, double h) {
    const pad = 28.0, panelMin = 320.0;
    final size = _boxSize(w, h, w - panelMin - pad * 3, h - pad * 2);
    return Row(children: [
      const SizedBox(width: pad),
      Center(child: _screen(size)),
      const SizedBox(width: pad),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, pad, pad, pad),
          child: DecoratedBox(
            decoration: BoxDecoration(color: Cc.panel, border: Border.all(color: Cc.lineFaint)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _titleBlock(size: 30, lines: 3),
                const SizedBox(height: 22),
                const SectionRule('Now playing'),
                const SizedBox(height: 12),
                _fact('Console', widget.game.console.name),
                _fact('Emulator', widget.game.emulator.name),
                _fact('Time', _elapsed),
                _fact('View', _full ? 'Full screen' : 'Windowed'),
                _fact('Menus', WinDock.showChrome ? 'Emulator menus shown' : 'Hidden'),
                const Spacer(),
                const SectionRule('View'),
                const SizedBox(height: 12),
                UnderlineTabs<bool>(
                  items: const [TabItem(false, 'Windowed'), TabItem(true, 'Full screen')],
                  selected: _full,
                  onSelected: _setFull,
                ),
                const SizedBox(height: 8),
                Text('F11 switches view while you play.', style: CcType.body(12, color: Cc.faint)),
                const SizedBox(height: 20),
                CcButton(WinDock.showChrome ? 'Hide emulator menus' : 'Show emulator menus',
                    () => _setChrome(!WinDock.showChrome),
                    kind: CcButtonKind.outline, icon: Icons.menu, expand: true),
                const SizedBox(height: 10),
                CcButton('Stop game', _stop, icon: Icons.stop, expand: true),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _titleBlock({double size = 22, int lines = 1}) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.game.console.name.toUpperCase(), style: CcType.kicker(10, color: Cc.accent)),
          const SizedBox(height: 4),
          Text(widget.game.title.toUpperCase(),
              maxLines: lines, overflow: TextOverflow.ellipsis, style: CcType.display(size, color: Cc.fg)),
        ],
      );

  Widget _emuLine() => Text('${widget.game.emulator.name.toUpperCase()}  ·  F11 FULL SCREEN',
      maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.kicker(10, color: Cc.dim));

  List<Widget> _controls() => [
        CcButton('Menus', () => _setChrome(!WinDock.showChrome),
            icon: Icons.menu, selected: WinDock.showChrome),
        const SizedBox(width: 10),
        CcButton(_full ? 'Windowed' : 'Full screen', () => _setFull(!_full),
            icon: _full ? Icons.fullscreen_exit : Icons.fullscreen),
        const SizedBox(width: 10),
        CcButton('Stop', _stop, kind: CcButtonKind.accent, icon: Icons.stop),
      ];

  Widget _fact(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          SizedBox(width: 90, child: Text(k.toUpperCase(), style: CcType.kicker(10, color: Cc.faint))),
          Expanded(child: Text(v, style: CcType.body(14, color: Cc.text))),
        ]),
      );

  /// The rectangle the emulator window is placed over.
  Widget _screen(Size size) => Container(
        key: _box,
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(color: const Color(0xFF000000), border: Border.all(color: Cc.line)),
        alignment: Alignment.center,
        child: _hwnd != null
            ? null
            : Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 160, child: TrackLine(null, height: 4)),
                const SizedBox(height: 12),
                Text('STARTING ${widget.game.emulator.name.toUpperCase()}',
                    style: CcType.kicker(11, color: Cc.dim)),
              ]),
      );
}
