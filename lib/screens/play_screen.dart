import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../romm/romm_models.dart';
import '../services/game_guides.dart';
import '../services/game_launcher.dart';
import '../services/win_dock.dart';
import '../ui/cc_widgets.dart';
import '../ui/romm_widgets.dart';
import '../ui/theme.dart';
import 'romm/game_screen.dart' show ScreenshotGallery;

/// Windows: the game runs inside Console Cabinet.
///
/// Windowed: the game takes 78% of the window's area at the console's shape,
/// centred with the title above and controls below. With the guide open (or
/// on wide monitors, 21:9 and up) the game sits to the left and the guide
/// panel runs down the right: RomM's info, achievements, screenshots and
/// notes, the StrategyWiki walkthrough and the Wikipedia history. Full screen: the emulator covers the monitor, borderless.
/// F11 switches between the two, even while the game has focus.
///
/// The emulator's menu bar, toolbar and status bar are cropped off unless
/// the player asks for them (to reach save states or emulator settings).
///
/// Stopping asks the emulator to close, as its own X would, so it saves
/// memory cards and settings; it is only killed if the player forces it.
class PlayScreen extends StatefulWidget {
  const PlayScreen({super.key, required this.game});
  final RunningGame game;

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen> {
  final _box = GlobalKey();
  Timer? _timer;
  Timer? _forceTimer;
  int? _hwnd;
  bool _exited = false;
  bool _left = false;
  bool _full = false;
  bool _guide = false;
  bool _stopping = false;
  bool _canForce = false;
  int _seconds = 0;
  Rom? _rom;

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
    _rom = widget.game.rom;
    WinDock.showChrome = false;
    WinDock.pressed(WinDock.vkF11); // clear a stale press
    widget.game.process.exitCode.then((_) => _onExit());
    _timer = Timer.periodic(const Duration(milliseconds: 120), (_) => _tick());
    _loadDetails();
  }

  /// The launcher passes the ROM from the list; the guide wants the full
  /// detail record (achievements, extras, notes).
  Future<void> _loadDetails() async {
    final id = widget.game.rom?.id;
    final api = context.romm.client;
    if (id == null || api == null) return;
    try {
      final r = await api.rom(id);
      if (mounted) setState(() => _rom = r);
    } catch (_) {
      // Keep the list record; the guide shows what it has.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _forceTimer?.cancel();
    if (!_exited) {
      // Untie the window from ours first: owned windows share our input
      // queue, so a dying emulator could otherwise stall the app.
      final h = _hwnd;
      if (h != null) WinDock.release(h);
      widget.game.process.kill();
    }
    WinDock.showChrome = false;
    WinDock.reset();
    WinDock.focusApp();
    super.dispose();
  }

  void _onExit() {
    if (_exited) return;
    _exited = true;
    _timer?.cancel();
    _forceTimer?.cancel();
    WinDock.reset();
    WinDock.focusApp();
    if (!mounted) return;
    setState(() {});
    // Leave after this frame, once nothing else is mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) => _leave());
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.of(context).pop();
  }

  void _tick() {
    if (!mounted || _exited) return;
    final secs = DateTime.now().difference(widget.game.startedAt).inSeconds;
    if (secs != _seconds) setState(() => _seconds = secs);
    if (_stopping) return;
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

  void _toggleGuide() {
    setState(() => _guide = !_guide);
    WinDock.reset();
  }

  /// Asks the emulator to close. If it's still running after a few seconds
  /// (often a "save before quitting?" prompt), the player can force it.
  void _stop() {
    if (_exited) {
      _leave();
      return;
    }
    if (_stopping) return;
    final asked = WinDock.askToClose(widget.game.process.pid);
    if (!asked) {
      widget.game.process.kill();
      return;
    }
    final h = _hwnd;
    if (h != null) WinDock.release(h);
    setState(() {
      _stopping = true;
      _canForce = false;
    });
    _forceTimer?.cancel();
    _forceTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_exited) setState(() => _canForce = true);
    });
  }

  void _forceStop() {
    final h = _hwnd;
    if (h != null) WinDock.release(h);
    widget.game.process.kill();
  }

  /// The emulator asked "are you sure?" and the player said no.
  void _keepPlaying() {
    _forceTimer?.cancel();
    setState(() {
      _stopping = false;
      _canForce = false;
    });
    WinDock.reset();
    final h = _hwnd;
    if (h != null) WinDock.focus(h);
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
                return (_guide || w / h >= 1.9) ? _wide(w, h) : _normal(w, h);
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
            width: math.min(w - pad * 2, math.max(size.width, 720)),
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
    const pad = 28.0;
    final panel = math.min(560.0, math.max(420.0, w * 0.32));
    final size = _boxSize(w, h, w - panel - pad * 3, h - pad * 2);
    return Row(children: [
      const SizedBox(width: pad),
      Expanded(child: Center(child: _screen(size))),
      const SizedBox(width: pad),
      SizedBox(
        width: panel,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, pad, pad, pad),
          child: DecoratedBox(
            decoration: BoxDecoration(color: Cc.panel, border: Border.all(color: Cc.lineFaint)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: _titleBlock(size: 26, lines: 2)),
                  const SizedBox(width: 12),
                  Text(_elapsed, style: CcType.kicker(12, color: Cc.dim)),
                ]),
                const SizedBox(height: 6),
                Text('${widget.game.emulator.name}  ·  ${_full ? 'Full screen' : 'Windowed'}',
                    style: CcType.body(12, color: Cc.dim)),
                const SizedBox(height: 14),
                Expanded(child: _GuidePanel(rom: _rom, game: widget.game)),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(
                    child: UnderlineTabs<bool>(
                      items: const [TabItem(false, 'Windowed'), TabItem(true, 'Full screen')],
                      selected: _full,
                      onSelected: _setFull,
                      size: 11,
                    ),
                  ),
                  CcIconBox(Icons.menu, () => _setChrome(!WinDock.showChrome),
                      tooltip: WinDock.showChrome ? 'Hide emulator menus' : 'Show emulator menus', size: 36),
                ]),
                const SizedBox(height: 6),
                Text('F11 switches view while you play.', style: CcType.body(11, color: Cc.faint)),
                const SizedBox(height: 14),
                Row(children: [
                  if (w / h < 1.9) ...[
                    Expanded(child: CcButton('Hide guide', _toggleGuide, icon: Icons.chevron_right, expand: true)),
                    const SizedBox(width: 10),
                  ],
                  Expanded(child: _stopButton(expand: true)),
                ]),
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

  Widget _stopButton({bool expand = false}) => _stopping
      ? CcButton('Stopping…', null, icon: Icons.hourglass_top, expand: expand)
      : CcButton('Stop', _stop, kind: CcButtonKind.accent, icon: Icons.stop, expand: expand);

  List<Widget> _controls() => [
        CcButton('Guide', _toggleGuide, icon: Icons.menu_book_outlined),
        const SizedBox(width: 10),
        CcButton('Menus', () => _setChrome(!WinDock.showChrome), icon: Icons.menu, selected: WinDock.showChrome),
        const SizedBox(width: 10),
        CcButton(_full ? 'Windowed' : 'Full screen', () => _setFull(!_full),
            icon: _full ? Icons.fullscreen_exit : Icons.fullscreen),
        const SizedBox(width: 10),
        _stopButton(),
      ];

  /// The rectangle the emulator window is placed over.
  Widget _screen(Size size) => Container(
        key: _box,
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(color: const Color(0xFF000000), border: Border.all(color: Cc.line)),
        alignment: Alignment.center,
        child: _stopping
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(width: 160, child: TrackLine(null, height: 4)),
                  const SizedBox(height: 12),
                  Text('CLOSING ${widget.game.emulator.name.toUpperCase()}',
                      style: CcType.kicker(11, color: Cc.dim)),
                  const SizedBox(height: 6),
                  Text('Letting it save before it quits.', style: CcType.body(12, color: Cc.faint)),
                  if (_canForce) ...[
                    const SizedBox(height: 18),
                    Text('Still open? It may be asking you something in its own window.',
                        textAlign: TextAlign.center, style: CcType.body(12, color: Cc.dim)),
                    const SizedBox(height: 12),
                    Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                      CcButton('Keep playing', _keepPlaying, icon: Icons.play_arrow),
                      CcButton('Force stop', _forceStop, kind: CcButtonKind.accent, icon: Icons.close),
                    ]),
                  ],
                ]),
              )
            : _hwnd != null
                ? null
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(width: 160, child: TrackLine(null, height: 4)),
                    const SizedBox(height: 12),
                    Text('STARTING ${widget.game.emulator.name.toUpperCase()}',
                        style: CcType.kicker(11, color: Cc.dim)),
                  ]),
      );
}

enum _Tab { info, guide, history, achievements, screens, notes }

/// What there is to know about the game while playing it: RomM's details,
/// the StrategyWiki walkthrough read in place, the game's history from
/// Wikipedia, RetroAchievements progress, screenshots and notes.
class _GuidePanel extends StatefulWidget {
  const _GuidePanel({required this.rom, required this.game});
  final Rom? rom;
  final RunningGame game;

  @override
  State<_GuidePanel> createState() => _GuidePanelState();
}

class _GuidePanelState extends State<_GuidePanel> {
  _Tab _tab = _Tab.info;

  /// The StrategyWiki page open in the Guide tab; null shows the chapters.
  String? _chapter;

  String get _title => rom?.name ?? widget.game.title;

  Rom? get rom => widget.rom;

  @override
  Widget build(BuildContext context) {
    final r = rom;
    final tabs = <TabItem<_Tab>>[
      const TabItem(_Tab.info, 'Info'),
      const TabItem(_Tab.guide, 'Guide'),
      const TabItem(_Tab.history, 'History'),
      if (r != null && (r.achievements.isNotEmpty || r.raId != null)) const TabItem(_Tab.achievements, 'Achievements'),
      if (r != null && r.screenshots.isNotEmpty) const TabItem(_Tab.screens, 'Screens'),
      if (r != null && r.extras.notes.isNotEmpty) const TabItem(_Tab.notes, 'Notes'),
    ];
    final tab = tabs.any((t) => t.value == _tab) ? _tab : _Tab.info;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      UnderlineTabs<_Tab>(items: tabs, selected: tab, onSelected: (t) => setState(() => _tab = t), size: 11),
      const SizedBox(height: 14),
      Expanded(
        child: ListView(
          key: ValueKey('$tab|$_chapter'),
          padding: EdgeInsets.zero,
          children: switch (tab) {
            _Tab.info => _info(),
            _Tab.achievements => _achievements(context),
            _Tab.screens => _screens(context),
            _Tab.guide => _guide(context),
            _Tab.history => _history(),
            _Tab.notes => _notes(),
          },
        ),
      ),
    ]);
  }

  Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  Widget _fact(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 96,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(k.toUpperCase(), style: CcType.kicker(9, color: Cc.faint)),
            ),
          ),
          Expanded(child: Text(v, style: CcType.body(12.5, color: Cc.text))),
        ]),
      );

  List<Widget> _info() {
    final r = rom;
    if (r == null) {
      return [Text('No RomM details for this game.', style: CcType.body(12, color: Cc.dim))];
    }
    final x = r.extras;
    final summary = r.summary?.trim() ?? '';
    final makers = x.companies.isNotEmpty ? x.companies : r.developers;
    return [
      if (r.genres.isNotEmpty) ...[
        Wrap(spacing: 6, runSpacing: 6, children: [for (final g in r.genres.take(4)) CcTag(g, size: 9)]),
        const SizedBox(height: 14),
      ],
      if (summary.isNotEmpty) ...[
        Text(summary, style: CcType.body(12.5, color: Cc.body)),
        const SizedBox(height: 18),
      ],
      if (x.players != null) _fact('Players', x.players!),
      if (x.gameModes.isNotEmpty) _fact('Modes', x.gameModes.join(', ')),
      if (makers.isNotEmpty) _fact('Made by', makers.take(3).join(', ')),
      if (r.releaseYear != null) _fact('Released', '${r.releaseYear}'),
      if (x.franchises.isNotEmpty) _fact('Franchise', x.franchises.join(', ')),
      if (x.ageRatings.isNotEmpty) _fact('Rated', x.ageRatings.take(3).join(' · ')),
      if (r.regions.isNotEmpty) _fact('Region', r.regions.join(', ')),
      if (x.hltb.isNotEmpty) ...[
        const SizedBox(height: 10),
        Text('HOW LONG TO BEAT', style: CcType.kicker(9.5, color: Cc.dim)),
        const SizedBox(height: 8),
        Wrap(spacing: 20, runSpacing: 8, children: [
          for (final (label, h) in x.hltb)
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(h >= 10 ? '${h.round()} h' : '${h.toStringAsFixed(1)} h', style: CcType.display(20)),
              Text(label.toUpperCase(), style: CcType.kicker(8.5, color: Cc.faint)),
            ]),
        ]),
      ],
    ];
  }

  List<Widget> _achievements(BuildContext context) {
    final r = rom!;
    final user = context.romm.user;
    final progress = user?.raProgress.where((p) => p.romRaId != null && p.romRaId == r.raId).firstOrNull;
    if (r.achievements.isEmpty) {
      return [Text('No achievements listed for this game.', style: CcType.body(12, color: Cc.dim))];
    }
    bool got(Achievement a) => progress?.earned.containsKey(a.badgeId) == true;
    final n = r.achievements.length;
    final earned = r.achievements.where(got).length;
    // Locked first, so the next one to go for is on top.
    final list = [...r.achievements]..sort((a, b) {
        final ga = got(a) ? 1 : 0, gb = got(b) ? 1 : 0;
        return ga != gb ? ga - gb : a.order - b.order;
      });
    return [
      Text('$earned OF $n UNLOCKED', style: CcType.label(11, color: Cc.fg)),
      const SizedBox(height: 8),
      TrackLine(earned / n, height: 8),
      if (user?.raUsername == null) ...[
        const SizedBox(height: 8),
        Text('Link your RetroAchievements username in Profile to track unlocks.',
            style: CcType.body(11, color: Cc.warn)),
      ],
      const SizedBox(height: 16),
      for (final a in list) _achievement(context, a, got(a)),
    ];
  }

  Widget _achievement(BuildContext context, Achievement a, bool got) {
    final img = context.romm.client?.resolveAsset(got ? a.badgeUrl : (a.badgeLockedUrl ?? a.badgeUrl));
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: 40,
          height: 40,
          child: Dimmed(
            brightness: got ? 1 : 0.55,
            grey: !got,
            child: RommImage(img, placeholder: ColoredBox(color: Cc.raised)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: CcType.body(12.5, color: got ? Cc.fg : Cc.text)),
            if (a.description.isNotEmpty) Text(a.description, style: CcType.body(11.5, color: Cc.dim)),
          ]),
        ),
        const SizedBox(width: 8),
        Text('${a.points}', style: CcType.kicker(10, color: got ? Cc.accent : Cc.faint)),
      ]),
    );
  }

  List<Widget> _screens(BuildContext context) {
    final shots = [for (final p in rom!.screenshots) context.romm.client?.resolveAsset(p)];
    return [
      LayoutBuilder(builder: (context, c) {
        final cw = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (i, url) in shots.indexed)
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => ScreenshotGallery.show(context, shots, i),
                child: Container(
                  width: cw,
                  height: cw * 10 / 16,
                  decoration: BoxDecoration(border: Border.all(color: Cc.lineFaint)),
                  child: RommImage(url, placeholder: ColoredBox(color: Cc.raised)),
                ),
              ),
            ),
        ]);
      }),
    ];
  }

  // ------------------------------------------------------- guide & history

  Widget _waiting(String what) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 140, child: TrackLine(null, height: 4)),
          const SizedBox(height: 10),
          Text(what, style: CcType.body(12, color: Cc.dim)),
        ]),
      );

  Widget _credit(String source, String license, String url) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: InkWell(
          onTap: () => _open(url),
          child: Text('From $source · $license · Open in browser ↗', style: CcType.body(11, color: Cc.faint)),
        ),
      );

  List<Widget> _blocks(List<GuideBlock> blocks) => [
        for (final b in blocks)
          switch (b.kind) {
            GuideKind.heading => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 8),
                child: Text(b.text.toUpperCase(), style: CcType.display(17, color: Cc.fg)),
              ),
            GuideKind.subheading => Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Text(b.text, style: CcType.label(12, color: Cc.accent)),
              ),
            GuideKind.paragraph => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: SelectableText(b.text, style: CcType.body(12.5, color: Cc.body)),
              ),
            GuideKind.bullet => Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6, right: 10),
                    child: Container(width: 5, height: 5, color: Cc.accent),
                  ),
                  Expanded(child: SelectableText(b.text, style: CcType.body(12.5, color: Cc.body))),
                ]),
              ),
            GuideKind.row => Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cc.lineFaint))),
                child: SelectableText(b.text, style: CcType.body(12, color: Cc.text)),
              ),
            GuideKind.image => Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: Image.network(
                      b.image!,
                      fit: BoxFit.contain,
                      alignment: Alignment.centerLeft,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  if (b.text.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(b.text, style: CcType.body(11, color: Cc.faint)),
                  ],
                ]),
              ),
          },
      ];

  List<Widget> _history() => [
        FutureBuilder<WikiArticle?>(
          future: GameGuides.history(_title, widget.game.console.name),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return _waiting('Looking up the game on Wikipedia…');
            final a = snap.data;
            if (a == null) {
              return Text(snap.hasError ? "Couldn't reach Wikipedia." : 'Wikipedia has no article for this game.',
                  style: CcType.body(12, color: Cc.dim));
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (a.image != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: Image.network(a.image!, fit: BoxFit.contain, errorBuilder: (_, _, _) => const SizedBox.shrink()),
                  ),
                ),
              const SizedBox(height: 8),
              Text(a.title.toUpperCase(), style: CcType.kicker(10, color: Cc.dim)),
              const SizedBox(height: 8),
              ..._blocks(a.blocks),
              _credit('Wikipedia', 'CC BY-SA 4.0', a.url),
            ]);
          },
        ),
      ];

  List<Widget> _guide(BuildContext context) => [
        FutureBuilder<StrategyGuide?>(
          future: GameGuides.guide(_title),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return _waiting('Looking for a walkthrough…');
            final g = snap.data;
            if (g == null) {
              return Text(
                  snap.hasError ? "Couldn't reach StrategyWiki." : 'StrategyWiki has no walkthrough for this game yet.',
                  style: CcType.body(12, color: Cc.dim));
            }
            final ch = _chapter;
            return ch == null || !g.pages.contains(ch) ? _chapters(g) : _chapterView(g, ch);
          },
        ),
        const SizedBox(height: 26),
        Text('MORE GUIDES', style: CcType.kicker(9.5, color: Cc.dim)),
        const SizedBox(height: 10),
        ..._guides(context),
      ];

  Widget _chapters(StrategyGuide g) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('WALKTHROUGH · ${g.pages.length} ${g.pages.length == 1 ? 'PAGE' : 'PAGES'}',
            style: CcType.kicker(9.5, color: Cc.dim)),
        const SizedBox(height: 4),
        Text(g.root, style: CcType.display(18, color: Cc.fg)),
        const SizedBox(height: 12),
        for (final (i, page) in g.pages.indexed)
          InkWell(
            onTap: () => setState(() => _chapter = page),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cc.lineFaint))),
              child: Row(children: [
                SizedBox(
                  width: 34,
                  child: Text((i + 1).toString().padLeft(2, '0'), style: CcType.kicker(10, color: Cc.faint)),
                ),
                Expanded(child: Text(g.chapterName(page), style: CcType.body(13, color: Cc.text))),
                Icon(Icons.chevron_right, size: 18, color: Cc.dim),
              ]),
            ),
          ),
        _credit('StrategyWiki', 'CC BY-SA', GameGuides.pageUrl(g.root)),
      ]);

  Widget _chapterView(StrategyGuide g, String page) {
    final i = g.pages.indexOf(page);
    final prev = i > 0 ? g.pages[i - 1] : null;
    final next = i + 1 < g.pages.length ? g.pages[i + 1] : null;
    final nav = Row(children: [
      CcButton('Chapters', () => setState(() => _chapter = null), icon: Icons.chevron_left, height: 32, fontSize: 10),
      const Spacer(),
      CcIconBox(Icons.arrow_back, prev == null ? null : () => setState(() => _chapter = prev),
          tooltip: 'Previous page', size: 32),
      const SizedBox(width: 6),
      CcIconBox(Icons.arrow_forward, next == null ? null : () => setState(() => _chapter = next),
          tooltip: 'Next page', size: 32),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      nav,
      const SizedBox(height: 14),
      Text('${g.root.toUpperCase()} · ${i + 1} / ${g.pages.length}', style: CcType.kicker(9.5, color: Cc.dim)),
      const SizedBox(height: 4),
      Text(g.chapterName(page), style: CcType.display(20, color: Cc.fg)),
      const SizedBox(height: 6),
      FutureBuilder<List<GuideBlock>>(
        future: GameGuides.page(page),
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return _waiting('Loading the page…');
          final blocks = snap.data ?? const [];
          if (blocks.isEmpty) {
            return Text(snap.hasError ? "Couldn't load this page." : 'This page is empty.',
                style: CcType.body(12, color: Cc.dim));
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _blocks(blocks));
        },
      ),
      _credit('StrategyWiki', 'CC BY-SA', GameGuides.pageUrl(page)),
      const SizedBox(height: 18),
      nav,
    ]);
  }

  List<Widget> _guides(BuildContext context) {
    final r = rom;
    final title = r?.name ?? widget.game.title;
    final console = widget.game.console.name;
    final q = Uri.encodeQueryComponent(title);
    final manualPath = r?.extras.manual;
    final manual = manualPath == null ? null : context.romm.client?.resolveAsset(manualPath);
    final trailer = r?.extras.youtubeId;
    final raId = r?.raId;
    Widget link(IconData icon, String name, String detail, String url) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: SettingBlock(
            title: name,
            subtitle: detail,
            trailing: Icon(icon, size: 18, color: Cc.dim),
            onTap: () => _open(url),
          ),
        );
    return [
      if (manual != null)
        link(Icons.menu_book_outlined, 'Game manual', 'The original instruction booklet, from RomM.', manual),
      if (trailer != null)
        link(Icons.play_circle_outline, 'Trailer', 'Watch on YouTube.', 'https://www.youtube.com/watch?v=$trailer'),
      link(Icons.article_outlined, 'GameFAQs', 'FAQs, walkthroughs and maps by players.',
          'https://gamefaqs.gamespot.com/search?game=$q'),
      link(Icons.auto_stories_outlined, 'StrategyWiki', 'Free, community-written strategy guides.',
          'https://strategywiki.org/w/index.php?search=$q'),
      link(Icons.ondemand_video_outlined, 'Video walkthroughs', 'Search YouTube for a playthrough.',
          'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent('$title $console walkthrough')}'),
      if (raId != null)
        link(Icons.emoji_events_outlined, 'RetroAchievements', "Achievement guides and the game's forum.",
            'https://retroachievements.org/game/$raId'),
      link(Icons.timer_outlined, 'HowLongToBeat', 'Completion times from other players.',
          'https://howlongtobeat.com/?q=$q'),
      const SizedBox(height: 8),
      Text('Opens in your browser. The game keeps running.', style: CcType.body(11, color: Cc.faint)),
    ];
  }

  List<Widget> _notes() => [
        for (final n in rom!.extras.notes)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Cc.raised, border: Border.all(color: Cc.lineFaint)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([n.author.isEmpty ? 'Your note' : n.author, if (n.title != null) n.title!].join(' · ').toUpperCase(),
                  style: CcType.kicker(9, color: Cc.accent)),
              const SizedBox(height: 6),
              SelectableText(n.text, style: CcType.body(12.5, color: Cc.text)),
            ]),
          ),
      ];
}
