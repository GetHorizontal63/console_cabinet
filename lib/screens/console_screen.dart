import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../ui/add_emulator_dialog.dart';
import '../ui/cc_widgets.dart';
import '../ui/romm_widgets.dart';
import '../ui/shell.dart';
import '../ui/theme.dart';
import '../widgets/task_row.dart';
import '../widgets/user_file_tile.dart';

/// Everything for one console: emulators, official firmware, and the files
/// the user has to supply.
class ConsoleScreen extends StatefulWidget {
  const ConsoleScreen({super.key, required this.services, required this.console});
  final AppServices services;
  final Console console;

  @override
  State<ConsoleScreen> createState() => _ConsoleScreenState();
}

class _ConsoleScreenState extends State<ConsoleScreen> {
  final _tasks = <String, TaskState>{};
  AppServices get s => widget.services;

  TaskState _task(String id) => _tasks.putIfAbsent(id, TaskState.new);
  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _edit([UserEmulator? u]) async {
    final saved = await showAddEmulator(context, s, console: widget.console, editing: u);
    if (saved != null) await s.saveUserEmulator(saved);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final os = HostOs.current;
    final cat = s.catalog;
    final c = widget.console;
    final emus = cat.catalogEmulatorsFor(c, os);
    final mine = [for (final u in cat.userEmulators) if (u.os == os && u.consoleIds.contains(c.id)) u];
    final missing = c.emulatorIds
        .map((id) => cat.emulators[id])
        .whereType<Emulator>()
        .where((e) => e.buildFor(os) == null)
        .toList();
    final firmware = cat.firmwareFor(c);
    final files = cat.userFilesFor(c);
    final installed = s.settings.installed;
    final wide = isWide(context);
    final gap = wide ? 12.0 : 10.0;

    final emuBlock = <Widget>[
      SectionRule('Emulators', size: wide ? 13 : 11),
      SizedBox(height: gap),
      if (emus.isEmpty && mine.isEmpty)
        Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: Text(
              'No built-in ${os.label} emulator for ${c.name} yet. When one comes along, add it here and '
              'games will start in it.',
              style: CcType.body(12, color: Cc.dim)),
        ),
      for (final e in emus)
        Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: _EmulatorCard(
            emulator: e,
            installedVersion: installed[e.id]?.version,
            exePath: installed[e.id]?.exePath,
            task: _task('emu:${e.id}'),
            services: s,
            refresh: _refresh,
          ),
        ),
      for (final u in mine)
        Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: _UserEmulatorCard(u, services: s, onEdit: () => _edit(u)),
        ),
      Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: Row(children: [
          CcButton('Add emulator', () => _edit(), icon: Icons.add, height: 36, fontSize: 10),
        ]),
      ),
      if (missing.isNotEmpty)
        Text('${os == HostOs.android ? 'Windows' : 'Android'} only: ${missing.map((e) => e.name).join(', ')}',
            style: CcType.body(11, color: Cc.mute)),
    ];

    final fwBlock = <Widget>[
      if (firmware.isNotEmpty) ...[
        SizedBox(height: wide ? 30 : 24),
        SectionRule('Official firmware', size: wide ? 13 : 11),
        const SizedBox(height: 6),
        Text('Downloaded straight from ${firmware.first.vendor}.', style: CcType.body(11, color: Cc.mute)),
        SizedBox(height: gap),
        for (final fw in firmware)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: Plate(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.system_update_alt, size: 20, color: Cc.accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      TrackedText(fw.name.toUpperCase(), style: CcType.label(11.5, color: Cc.fg)),
                      const SizedBox(height: 2),
                      Text(fw.fileName, style: CcType.body(10.5, color: Cc.mute)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  CcButton(
                    'Download',
                    _task('fw:${fw.id}').running
                        ? null
                        : () => runTask(_task('fw:${fw.id}'), _refresh,
                            (onStatus) => s.installer.fetchFirmware(fw, onStatus: onStatus)),
                    kind: CcButtonKind.inverse,
                    height: 36,
                    fontSize: 10,
                  ),
                ]),
                TaskStatus(task: _task('fw:${fw.id}'), services: s, refresh: _refresh),
              ]),
            ),
          ),
      ],
    ];

    final filesBlock = <Widget>[
      if (files.isNotEmpty) ...[
        SectionRule('Files only you can provide', size: wide ? 13 : 11),
        const SizedBox(height: 6),
        Text(
          'These come from your own console. Console Cabinet checks them and puts them in place, '
          'but never downloads them.',
          style: CcType.body(11, color: Cc.mute),
        ),
        SizedBox(height: gap),
        for (final f in files)
          Padding(
            padding: EdgeInsets.only(bottom: gap),
            child: UserFileTile(file: f, services: s),
          ),
      ],
    ];

    final names = [...emus.map((e) => e.name), ...mine.map((u) => u.name)];
    final second = names.isEmpty ? 'No ${os.label} emulator yet' : names.join(' · ');

    if (wide) {
      final w = DesktopWidth.widthFor(MediaQuery.sizeOf(context).width); // the content column, not the window
      final left = (w * 0.08).clamp(40.0, 160.0).toDouble();
      return PushedFrame(
        active: ShellTab.emulators,
        child: Stack(children: [
          Positioned.fill(child: GuideLines(xs: const [0.5], ys: const [250])),
          Positioned.fill(
            child: ListView(padding: EdgeInsets.fromLTRB(left, 130, 40, 100), children: [
              PageTitle(c.name.toUpperCase(),
                  code: '${c.id.toUpperCase()} · ${c.maker.toUpperCase()} ▾',
                  second: second,
                  size: c.name.length > 24 ? 38 : 46),
              const SizedBox(height: 40),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [...emuBlock, ...fwBlock]),
                ),
                if (filesBlock.isNotEmpty) ...[
                  const SizedBox(width: 40),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: filesBlock)),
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
      child: ListView(
        padding: EdgeInsets.fromLTRB(18, top + 28, 18, PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
        children: [
          PageTitle(c.name.toUpperCase(), second: second, size: c.name.length > 18 ? 22 : 30),
          const SizedBox(height: 24),
          ...emuBlock,
          ...fwBlock,
          if (filesBlock.isNotEmpty) ...[const SizedBox(height: 24), ...filesBlock],
        ],
      ),
    );
  }
}

class _EmulatorCard extends StatelessWidget {
  const _EmulatorCard({
    required this.emulator,
    required this.installedVersion,
    required this.exePath,
    required this.task,
    required this.services,
    required this.refresh,
  });

  final Emulator emulator;
  final String? installedVersion;
  final String? exePath;
  final TaskState task;
  final AppServices services;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final e = emulator;
    final isInstalled = installedVersion != null;
    final exe = exePath;
    final home = e.homepage;
    final meta = [
      if (e.license.isNotEmpty) e.license,
      if (isInstalled) 'Installed ${installedVersion!.isEmpty ? '' : 'v$installedVersion'}',
    ].join(' · ');
    return Plate(
      edge: isInstalled,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                TrackedText(e.name.toUpperCase(), style: CcType.display(17)),
                if (e.experimental) const CcTag('Experimental', muted: true),
              ]),
              if (meta.isNotEmpty) ...[
                const SizedBox(height: 4),
                TrackedText(meta.toUpperCase(), style: CcType.label(9.5, color: isInstalled ? Cc.accent : Cc.mute)),
              ],
            ]),
          ),
          if (home != null)
            CcIconBox(Icons.open_in_new, () => services.installer.openPage(home), tooltip: 'Project page', size: 34),
        ]),
        if (e.notes != null) ...[
          const SizedBox(height: 8),
          Text(e.notes!, style: CcType.body(11, color: Cc.dim)),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          CcButton(
            isInstalled ? 'Update' : 'Install',
            task.running
                ? null
                : () => runTask(task, refresh, (onStatus) => services.installer.installEmulator(e, onStatus: onStatus)),
            kind: CcButtonKind.accent,
            height: 36,
            fontSize: 10,
          ),
          if (exe != null) CcButton('Launch', () => services.installer.launch(exe), icon: Icons.play_arrow, height: 36, fontSize: 10),
        ]),
        TaskStatus(task: task, services: services, refresh: refresh),
      ]),
    );
  }
}

/// An emulator the user added for this console: where it is, and edit.
class _UserEmulatorCard extends StatelessWidget {
  const _UserEmulatorCard(this.u, {required this.services, required this.onEdit});
  final UserEmulator u;
  final AppServices services;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final where = u.os == HostOs.windows ? (u.exe ?? '') : (u.package ?? '');
    final exe = u.exe;
    return Plate(
      edge: true,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          TrackedText(u.name.toUpperCase(), style: CcType.display(17)),
          const CcTag('Added by you', muted: true),
        ]),
        const SizedBox(height: 4),
        Text(where, style: CcType.body(10.5, color: Cc.mute)),
        if (u.os == HostOs.android) ...[
          const SizedBox(height: 2),
          Text(u.handoff.label, style: CcType.body(10.5, color: Cc.dim)),
        ],
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          CcButton('Edit', onEdit, icon: Icons.edit_outlined, height: 36, fontSize: 10),
          if (exe != null) CcButton('Launch', () => services.installer.launch(exe), icon: Icons.play_arrow, height: 36, fontSize: 10),
        ]),
      ]),
    );
  }
}
