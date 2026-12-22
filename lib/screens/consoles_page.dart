import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../services/catalog_service.dart';
import '../ui/add_emulator_dialog.dart';
import '../ui/cc_widgets.dart';
import '../ui/pad_navigator.dart';
import '../ui/romm_actions.dart' show push;
import '../ui/romm_widgets.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../widgets/task_row.dart';
import 'console_screen.dart';
import 'setup_screen.dart';

/// Pick the consoles you own, then set them all up at once.
class ConsolesPage extends StatefulWidget {
  const ConsolesPage({super.key, required this.services});
  final AppServices services;

  @override
  State<ConsolesPage> createState() => _ConsolesPageState();
}

class _ConsolesPageState extends State<ConsolesPage> {
  final _selected = <String>{};
  final _tasks = <String, TaskState>{};
  String? _focus;
  bool _refreshing = false;
  AppServices get s => widget.services;

  TaskState _task(String id) => _tasks.putIfAbsent(id, TaskState.new);
  void _redraw() {
    if (mounted) setState(() {});
  }

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await s.refreshCatalog();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Refresh failed: $e')));
      }
    }
    if (mounted) setState(() => _refreshing = false);
  }

  void _toggle(Console c) => setState(() {
        if (!_selected.remove(c.id)) _selected.add(c.id);
      });

  Future<void> _openSetup() async {
    final chosen = s.catalog.consoles.where((c) => _selected.contains(c.id)).toList();
    await push<void>(context, SetupScreen(services: s, consoles: chosen));
    _redraw();
  }

  Future<void> _open(Console c) async {
    await push<void>(context, ConsoleScreen(services: s, console: c));
    _redraw();
  }

  Future<void> _addEmulator(Console c) async {
    final u = await showAddEmulator(context, s, console: c);
    if (u != null) await s.saveUserEmulator(u);
    _redraw();
  }

  /// Consoles in the order chosen on this page (A–Z or launch year).
  List<Console> get _sorted => sortConsoles(s.catalog.consoles, s.settings.consoleSort);

  Widget _sortTabs({required double size}) => UnderlineTabs<ConsoleSort>(
        size: size,
        scroll: false,
        items: [for (final v in ConsoleSort.values) TabItem(v, v.label)],
        selected: s.settings.consoleSort,
        onSelected: (v) async {
          await s.settings.setConsoleSort(v);
          _redraw();
        },
      );

  String get _setupLabel => 'Set up ${_selected.length} console${_selected.length == 1 ? '' : 's'}';

  String get _codeLine {
    final origin = switch (s.loaded.origin) {
      CatalogOrigin.remote => 'latest from GitHub',
      CatalogOrigin.cached => 'last downloaded',
      CatalogOrigin.bundled => 'built in',
    };
    return 'Catalog ${s.catalog.updated} · $origin';
  }

  Widget? _offline({required bool mobile}) {
    if (s.loaded.origin == CatalogOrigin.remote) return null;
    return Text(
      'Offline: using the ${s.loaded.origin == CatalogOrigin.cached ? 'last downloaded' : 'built-in'} '
      'catalog from ${s.catalog.updated}.',
      style: CcType.body(mobile ? 10.5 : 11.5, color: Cc.warn),
    );
  }

  @override
  Widget build(BuildContext context) => isWide(context) ? _desktop(context) : _mobile(context);

  // ------------------------------------------------------------------ desktop

  Widget _desktop(BuildContext context) {
    final os = HostOs.current;
    final cat = s.catalog;
    final consoles = _sorted;
    final available = consoles.where((c) => cat.emulatorsFor(c, os).isNotEmpty);
    final focus = consoles.where((c) => c.id == _focus).firstOrNull ?? available.firstOrNull ?? consoles.firstOrNull;
    final offline = _offline(mobile: false);

    return DesktopPage(
      onRefresh: _refresh,
      header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            flex: 6,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CodeLabel('EMU-CAT ${cat.updated} ▾'),
              const SizedBox(height: 12),
              const PageTitle('Emulators', second: 'Set up your consoles', size: 46),
            ]),
          ),
          const SizedBox(width: 30),
          Expanded(
            flex: 4,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text(
                  "Select the consoles you own, then set them all up at once. Emulators come from their "
                  "developers' official releases; firmware only where the console maker publishes it.",
                  style: CcType.body(12, color: Cc.dim),
                ),
              ),
              const SizedBox(width: 14),
              CcIconBox(Icons.refresh, _refreshing ? null : _refresh, tooltip: 'Refresh catalog', busy: _refreshing),
            ]),
          ),
        ]),
        if (offline != null) ...[const SizedBox(height: 14), offline],
        const SizedBox(height: 22),
        // Always in reach while the list scrolls.
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 24, runSpacing: 12, children: [
          CcButton(
            _selected.isEmpty ? 'Select consoles to set up' : _setupLabel,
            _selected.isEmpty ? null : _openSetup,
            kind: CcButtonKind.accent,
            trailingIcon: Icons.keyboard_double_arrow_right,
            height: 46,
          ),
          if (_selected.isNotEmpty) CcButton('Clear', () => setState(_selected.clear), height: 46),
          _sortTabs(size: 11),
          CodeLabel(_codeLine.toUpperCase()),
        ]),
      ]),
      slivers: [
        SliverToBoxAdapter(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 6,
              child: LayoutBuilder(builder: (context, box) {
                final cols = box.maxWidth >= 1100 ? 4 : box.maxWidth >= 560 ? 3 : 2;
                final cw = (box.maxWidth - 14 * (cols - 1)) / cols;
                return Wrap(spacing: 14, runSpacing: 14, children: [
                  for (final c in consoles)
                    SizedBox(
                      width: cw,
                      height: 104,
                      child: _SelectCard(
                        console: c,
                        emulators: cat.emulatorsFor(c, os),
                        selected: _selected.contains(c.id),
                        focused: c.id == focus?.id,
                        onFocus: () => setState(() => _focus = c.id),
                        onOpen: () => _open(c),
                        onToggle: () => _toggle(c),
                      ),
                    ),
                ]);
              }),
            ),
            const SizedBox(width: 40),
            Expanded(
              flex: 4,
              child: focus == null
                  ? const SizedBox.shrink()
                  : _FocusPanel(
                      console: focus,
                      services: s,
                      task: _task,
                      refresh: _redraw,
                      onFiles: () => _open(focus),
                      onAdd: () => _addEmulator(focus),
                    ),
            ),
          ]),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------- mobile

  Widget _mobile(BuildContext context) {
    final os = HostOs.current;
    final cat = s.catalog;
    final consoles = _sorted;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final offline = _offline(mobile: true);

    return Stack(children: [
      Positioned.fill(child: GuideLines(xs: const [0.067])),
      Positioned.fill(
        child: RefreshIndicator(
          onRefresh: _refresh,
          color: Cc.accent,
          child: ListView(
            padding: EdgeInsets.fromLTRB(18, top + 34, 18, bottom + (_selected.isEmpty ? 24 : 90)),
            children: [
              Row(children: [
                Expanded(child: CodeLabel('EMU-CAT ${cat.updated} ▾')),
                CcIconBox(Icons.refresh, _refreshing ? null : _refresh,
                    tooltip: 'Refresh catalog', size: 34, busy: _refreshing),
              ]),
              const SizedBox(height: 6),
              const PageTitle('Emulators', second: 'Set up your consoles', size: 30),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(left: 26),
                child: Text(
                  'Tick the consoles you own, then set them up at once. Tap one for its emulators, '
                  'firmware and your own files.',
                  style: CcType.body(11, color: Cc.dim),
                ),
              ),
              if (offline != null) ...[
                const SizedBox(height: 10),
                Padding(padding: const EdgeInsets.only(left: 26), child: offline),
              ],
              const SizedBox(height: 18),
              Padding(padding: const EdgeInsets.only(left: 26), child: _sortTabs(size: 10.5)),
              const SizedBox(height: 14),
              for (final c in consoles)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _SelectRow(
                    console: c,
                    emulators: cat.emulatorsFor(c, os),
                    selected: _selected.contains(c.id),
                    onOpen: () => _open(c),
                    onToggle: () => _toggle(c),
                  ),
                ),
              const SizedBox(height: 10),
              CodeLabel(_codeLine.toUpperCase()),
            ],
          ),
        ),
      ),
      if (_selected.isNotEmpty)
        Positioned(
          left: 18,
          right: 18,
          bottom: bottom + 14,
          child: CcButton(_setupLabel, _openSetup,
              kind: CcButtonKind.accent, trailingIcon: Icons.keyboard_double_arrow_right, expand: true, height: 48),
        ),
    ]);
  }
}

String _emuLine(List<Emulator> emus) => emus.isEmpty
    ? 'No built-in ${HostOs.current.label} emulator yet · add your own'
    : emus.map((e) => e.name).join(' · ');

/// Desktop select card: maker, short name, emulators and a check box. The
/// focused card is filled with the accent; selected cards get a wash and border.
class _SelectCard extends StatefulWidget {
  const _SelectCard({
    required this.console,
    required this.emulators,
    required this.selected,
    required this.focused,
    required this.onFocus,
    required this.onOpen,
    required this.onToggle,
  });

  final Console console;
  final List<Emulator> emulators;
  final bool selected;
  final bool focused;
  final VoidCallback onFocus;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  @override
  State<_SelectCard> createState() => _SelectCardState();
}

class _SelectCardState extends State<_SelectCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.console;
    final hot = widget.focused;
    final sel = widget.selected;
    final kc = hot ? Cc.onAccent : Cc.dim;
    final fg = hot ? Cc.onAccent : Cc.fg;
    return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: FocusableActionDetector(
          // Controller: A picks the console (like a click), X ticks it.
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
              widget.onFocus();
              return null;
            }),
            PadSecondaryIntent: CallbackAction<PadSecondaryIntent>(onInvoke: (_) {
              widget.onToggle();
              return null;
            }),
          },
          child: GestureDetector(
          onTap: widget.onFocus,
          onDoubleTap: widget.onOpen,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: hot ? Cc.accent : (sel ? Cc.accent.withValues(alpha: 0.16) : Cc.panel),
              border: Border.all(color: hot || sel ? Cc.accent : (_hover ? Cc.fgA(0.3) : Cc.line)),
              boxShadow: hot ? Cc.glow(0.5, 28) : null,
            ),
            child: Stack(children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.only(right: 26),
                  child: TrackedText([c.maker, if (c.year != null) '${c.year}'].join(' · ').toUpperCase(),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.kicker(7.5, color: kc)),
                ),
                const SizedBox(height: 6),
                TrackedText(c.shortName.toUpperCase(),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.display(17, color: fg)),

                const SizedBox(height: 6),
                Text(_emuLine(widget.emulators),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: CcType.body(10.5, color: kc).copyWith(height: 1.3)),
              ]),
              Positioned(
                right: 0,
                top: 0,
                child: Semantics(
                  checked: sel,
                  label: 'Select ${c.shortName}',
                  child: GestureDetector(
                    onTap: widget.onToggle,
                    child: CcCheck(sel, onAccent: hot),
                  ),
                ),
              ),
            ]),
          ),
        ),
        ),
    );
  }
}

/// Mobile row: short name, emulators and a check box. Tapping the row opens
/// the console; the box selects it.
class _SelectRow extends StatelessWidget {
  const _SelectRow({
    required this.console,
    required this.emulators,
    required this.selected,
    required this.onOpen,
    required this.onToggle,
  });

  final Console console;
  final List<Emulator> emulators;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Material(
        color: selected ? Cc.accent.withValues(alpha: 0.16) : Cc.panel,
        shape: Border.all(color: selected ? Cc.accent : Cc.line),
        child: InkWell(
          onTap: onOpen,
          onLongPress: onToggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 58),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    TrackedText(console.shortName.toUpperCase(), style: CcType.display(14)),
                    const SizedBox(height: 2),
                    Text([console.name, console.maker, if (console.year != null) '${console.year}'].join(' · '),
                        style: CcType.body(9.5, color: Cc.mute)),
                    const SizedBox(height: 3),
                    Text(_emuLine(emulators), style: CcType.body(10.5, color: Cc.dim).copyWith(height: 1.3)),
                  ]),
                ),
                Semantics(
                  checked: selected,
                  label: 'Select ${console.shortName}',
                  child: InkResponse(
                    onTap: onToggle,
                    radius: 22,
                    child: Padding(padding: const EdgeInsets.all(8), child: CcCheck(selected, size: 22)),
                  ),
                ),
              ]),
            ),
          ),
        ),
    );
  }
}

/// The focused console: its name, a controller drawn with callouts for the
/// emulator, firmware, user files and install state, and the main actions.
class _FocusPanel extends StatelessWidget {
  const _FocusPanel({
    required this.console,
    required this.services,
    required this.task,
    required this.refresh,
    required this.onFiles,
    required this.onAdd,
  });

  final Console console;
  final AppServices services;
  final TaskState Function(String id) task;
  final VoidCallback refresh;
  final VoidCallback onFiles;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final cat = services.catalog;
    final os = HostOs.current;
    final emus = cat.emulatorsFor(console, os);
    final emu = emus.firstOrNull;
    final firmware = cat.firmwareFor(console);
    final files = cat.userFilesFor(console);
    final userEmu = emu == null ? null : cat.userEmulator(emu.id);
    final rec = emu == null || userEmu != null ? null : services.settings.installed[emu.id];
    final t = emu == null || userEmu != null ? null : task('emu:${emu.id}');
    final exe = userEmu?.exe ?? rec?.exePath;

    final tl = emu == null ? 'No ${os.label} emulator' : 'Emulator · ${emu.name}';
    final tr = firmware.isEmpty ? 'Firmware · not needed' : 'Firmware · from ${firmware.first.vendor}';
    final bl = files.isEmpty ? 'Your files · none' : 'BIOS / keys · you provide';
    final br = userEmu != null
        ? 'Added by you'
        : rec == null
            ? 'Not installed'
            : 'Installed · ${rec.version.isEmpty ? 'yes' : 'v${rec.version}'}';

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 12, children: [
        TrackedText(console.shortName.toUpperCase(), style: CcType.display(30)),
        if (emu != null) TrackedText(emu.name.toUpperCase(), style: CcType.display(18, color: Cc.second)),
      ]),
      const SizedBox(height: 4),
      Text(console.name, style: CcType.body(11, color: Cc.mute)),
      const SizedBox(height: 14),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 420,
          height: 300,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _PadPainter(Cc.fg, Cc.fgA(0.55), Cc.bg))),
            Positioned(left: 20, top: 22, child: TrackedText(tl.toUpperCase(), style: CcType.label(9.5, color: Cc.fg))),
            Positioned(right: 8, top: 22, child: TrackedText(tr.toUpperCase(), style: CcType.label(9.5, color: Cc.fg))),
            Positioned(left: 10, top: 252, child: TrackedText(bl.toUpperCase(), style: CcType.label(9.5, color: Cc.fg))),
            Positioned(
              right: 8,
              top: 252,
              child: TrackedText(br.toUpperCase(),
                  style: CcType.label(9.5, color: rec == null && userEmu == null ? Cc.mute : Cc.accent)),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (emu != null && t != null)
          CcButton(
            '${rec == null ? 'Install' : 'Update'} ${emu.name}',
            t.running
                ? null
                : () => runTask(t, refresh, (onStatus) => services.installer.installEmulator(emu, onStatus: onStatus)),
            kind: CcButtonKind.accent,
            height: 38,
          ),
        if (exe != null) CcButton('Launch', () => services.installer.launch(exe), height: 38),
        CcButton('Files & firmware', onFiles, height: 38),
        CcButton('Add emulator', onAdd, icon: Icons.add, height: 38),
      ]),
      if (t != null) TaskStatus(task: t, services: services, refresh: refresh),
    ]);
  }
}

/// A plain controller outline with four callout leaders.
class _PadPainter extends CustomPainter {
  _PadPainter(this.fg, this.leader, this.bg);
  final Color fg;
  final Color leader;
  final Color bg;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final body = Path()
      ..moveTo(110, 120)
      ..lineTo(310, 120)
      ..cubicTo(336, 120, 354, 140, 354, 168)
      ..lineTo(354, 188)
      ..cubicTo(354, 222, 328, 240, 308, 226)
      ..lineTo(270, 200)
      ..lineTo(150, 200)
      ..lineTo(112, 226)
      ..cubicTo(92, 240, 66, 222, 66, 188)
      ..lineTo(66, 168)
      ..cubicTo(66, 140, 84, 120, 110, 120)
      ..close();
    canvas.drawPath(body, line);
    canvas.drawLine(const Offset(120, 160), const Offset(120, 186), line);
    canvas.drawLine(const Offset(107, 173), const Offset(133, 173), line);
    canvas.drawCircle(const Offset(292, 160), 6, line);
    canvas.drawCircle(const Offset(312, 180), 6, line);

    final lead = Paint()
      ..color = leader
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    void callout(List<Offset> pts) {
      final p = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final o in pts.skip(1)) {
        p.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(p, lead);
      canvas.drawCircle(pts.first, 6, Paint()..color = bg);
      canvas.drawCircle(pts.first, 6, line);
      canvas.drawCircle(pts.first, 2, Paint()..color = fg);
    }

    callout(const [Offset(150, 120), Offset(110, 40), Offset(20, 40)]);
    callout(const [Offset(282, 120), Offset(322, 40), Offset(412, 40)]);
    callout(const [Offset(130, 210), Offset(90, 270), Offset(10, 270)]);
    callout(const [Offset(300, 220), Offset(330, 270), Offset(410, 270)]);
  }

  @override
  bool shouldRepaint(_PadPainter old) => old.fg != fg || old.leader != leader || old.bg != bg;
}
