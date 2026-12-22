import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../ui/cc_widgets.dart';
import '../ui/romm_widgets.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../widgets/task_row.dart';
import '../widgets/user_file_tile.dart';

/// Sets up several consoles at once: installs the chosen emulators and
/// downloads official firmware one after another, then lists the files the
/// user still has to provide.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.services, required this.consoles});
  final AppServices services;
  final List<Console> consoles;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  AppServices get s => widget.services;

  final _emulators = <Emulator>[];
  final _firmware = <Firmware>[];
  final _files = <UserFile>[];
  final _chosen = <String>{};
  final _tasks = <String, TaskState>{};
  bool _running = false;
  bool _ran = false;

  @override
  void initState() {
    super.initState();
    final cat = s.catalog;
    final os = HostOs.current;
    for (final c in widget.consoles) {
      final emus = cat.catalogEmulatorsFor(c, os);
      for (final e in emus) {
        if (!_emulators.any((x) => x.id == e.id)) _emulators.add(e);
      }
      // Each console's first emulator is picked by default.
      if (emus.isNotEmpty) _chosen.add('emu:${emus.first.id}');
      for (final f in cat.firmwareFor(c)) {
        if (!_firmware.any((x) => x.id == f.id)) {
          _firmware.add(f);
          _chosen.add('fw:${f.id}');
        }
      }
      for (final u in cat.userFilesFor(c)) {
        if (!_files.any((x) => x.id == u.id)) _files.add(u);
      }
    }
  }

  TaskState _task(String id) => _tasks.putIfAbsent(id, TaskState.new);
  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _run() async {
    setState(() => _running = true);
    for (final e in _emulators) {
      final id = 'emu:${e.id}';
      if (!_chosen.contains(id) || !mounted) continue;
      await runTask(_task(id), _refresh,
          (onStatus) => s.installer.installEmulator(e, onStatus: onStatus, autoOpen: false));
    }
    for (final f in _firmware) {
      final id = 'fw:${f.id}';
      if (!_chosen.contains(id) || !mounted) continue;
      await runTask(_task(id), _refresh,
          (onStatus) => s.installer.fetchFirmware(f, onStatus: onStatus, autoOpen: false));
    }
    if (mounted) {
      setState(() {
        _running = false;
        _ran = true;
      });
    }
  }

  Widget _row(String id, String title, String subtitle) {
    final t = _task(id);
    final on = _chosen.contains(id);
    final locked = _running || _ran;
    return Material(
      color: on ? Cc.accent.withValues(alpha: 0.10) : Cc.panel,
      shape: Border.all(color: on ? Cc.accent : Cc.line),
      child: InkWell(
        onTap: locked ? null : () => setState(() => on ? _chosen.remove(id) : _chosen.add(id)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Semantics(checked: on, label: title, child: Opacity(opacity: locked ? 0.5 : 1, child: CcCheck(on))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TrackedText(title.toUpperCase(), style: CcType.label(11.5, color: Cc.fg)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: CcType.body(10.5, color: Cc.mute)),
                ]),
              ),
            ]),
            TaskStatus(task: t, services: s, refresh: _refresh),
          ]),
        ),
      ),
    );
  }

  Widget _action({required bool wide}) => _ran
      ? CcButton('Done', () => Navigator.of(context).pop(),
          kind: CcButtonKind.inverse, icon: Icons.check, expand: !wide, height: 46)
      : CcButton(_running ? 'Working…' : 'Start', _running || _chosen.isEmpty ? null : _run,
          kind: CcButtonKind.accent,
          trailingIcon: Icons.keyboard_double_arrow_right,
          expand: !wide,
          height: 46);

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final gap = wide ? 10.0 : 8.0;
    String consolesUsing(Emulator e) => widget.consoles
        .where((c) => c.emulatorIds.contains(e.id))
        .map((c) => c.name)
        .join(', ');
    final n = widget.consoles.length;
    final title = 'Set up $n console${n == 1 ? '' : 's'}';
    final second = widget.consoles.map((c) => c.shortName).join(' · ');

    final left = <Widget>[
      SectionRule('Emulators', size: wide ? 13 : 11),
      SizedBox(height: gap + 2),
      for (final e in _emulators)
        Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: _row('emu:${e.id}', e.name + (e.experimental ? ' (experimental)' : ''), consolesUsing(e)),
        ),
      if (_firmware.isNotEmpty) ...[
        SizedBox(height: wide ? 24 : 20),
        SectionRule('Official firmware', size: wide ? 13 : 11),
        SizedBox(height: gap + 2),
        for (final f in _firmware)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: _row('fw:${f.id}', f.name, 'From ${f.vendor}: ${f.fileName}'),
          ),
      ],
    ];

    final right = <Widget>[
      if (_files.isNotEmpty) ...[
        SectionRule('Files only you can provide', size: wide ? 13 : 11),
        const SizedBox(height: 6),
        Text(
          _ran
              ? 'Select each file you dumped from your own console.'
              : 'After setup, select the files you dumped from your own console. '
                  'Console Cabinet never downloads these.',
          style: CcType.body(11, color: Cc.mute),
        ),
        SizedBox(height: gap + 2),
        for (final f in _files)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: UserFileTile(file: f, services: s),
          ),
      ],
    ];

    if (wide) {
      final w = DesktopWidth.widthFor(MediaQuery.sizeOf(context).width); // the content column, not the window
      final pad = (w * 0.08).clamp(40.0, 160.0).toDouble();
      return PushedFrame(
        active: ShellTab.emulators,
        child: Stack(children: [
          Positioned.fill(child: GuideLines(xs: const [0.5], ys: const [250])),
          Positioned.fill(
            child: ListView(padding: EdgeInsets.fromLTRB(pad, 130, 40, 100), children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: PageTitle(title, code: 'SETUP ▾', second: second, size: 46)),
                const SizedBox(width: 20),
                _action(wide: true),
              ]),
              const SizedBox(height: 40),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: left)),
                if (right.isNotEmpty) ...[
                  const SizedBox(width: 40),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: right)),
                ],
              ]),
            ]),
          ),
        ]),
      );
    }

    final top = MediaQuery.paddingOf(context).top;
    return PushedFrame(
      active: ShellTab.emulators,
      action: _action(wide: false),
      child: ListView(
        padding: EdgeInsets.fromLTRB(18, top + 28, 18, PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
        children: [
          PageTitle(title, second: second, size: 28),
          const SizedBox(height: 24),
          ...left,
          if (right.isNotEmpty) ...[const SizedBox(height: 24), ...right],
        ],
      ),
    );
  }
}
