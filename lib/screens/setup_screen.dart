import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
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
      final emus = cat.emulatorsFor(c, os);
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CheckboxListTile(
            value: _chosen.contains(id),
            onChanged: _running || _ran
                ? null
                : (v) => setState(() => v == true ? _chosen.add(id) : _chosen.remove(id)),
            title: Text(title),
            subtitle: Text(subtitle),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: TaskStatus(task: t, services: s, refresh: _refresh),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    String consolesUsing(Emulator e) => widget.consoles
        .where((c) => c.emulatorIds.contains(e.id))
        .map((c) => c.name)
        .join(', ');

    return Scaffold(
      appBar: AppBar(title: Text('Set up ${widget.consoles.length} console${widget.consoles.length == 1 ? '' : 's'}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Emulators', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final e in _emulators)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _row('emu:${e.id}', e.name + (e.experimental ? ' (experimental)' : ''), consolesUsing(e)),
          ),
        if (_firmware.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Official firmware', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final f in _firmware)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _row('fw:${f.id}', f.name, 'From ${f.vendor}: ${f.fileName}'),
            ),
        ],
        if (_files.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Files only you can provide', style: theme.textTheme.titleMedium),
          Text(
            _ran
                ? 'Select each file you dumped from your own console.'
                : 'After setup, select the files you dumped from your own console. '
                    'Console Cabinet never downloads these.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final f in _files)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: UserFileTile(file: f, services: s),
            ),
        ],
        const SizedBox(height: 80),
      ]),
      floatingActionButton: _ran
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.done),
              label: const Text('Done'),
            )
          : FloatingActionButton.extended(
              onPressed: _running || _chosen.isEmpty ? null : _run,
              icon: _running
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.play_arrow),
              label: Text(_running ? 'Working…' : 'Start'),
            ),
    );
  }
}
