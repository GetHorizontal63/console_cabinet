import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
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

  @override
  Widget build(BuildContext context) {
    final os = HostOs.current;
    final cat = s.catalog;
    final c = widget.console;
    final emus = cat.emulatorsFor(c, os);
    final missing = c.emulatorIds
        .map((id) => cat.emulators[id])
        .whereType<Emulator>()
        .where((e) => e.buildFor(os) == null)
        .toList();
    final firmware = cat.firmwareFor(c);
    final files = cat.userFilesFor(c);
    final installed = s.settings.installed;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(c.name)),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Emulators', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        if (emus.isEmpty) Text('No ${os.label} emulator for ${c.name} yet.'),
        for (final e in emus)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _EmulatorCard(
              emulator: e,
              installedVersion: installed[e.id]?.version,
              exePath: installed[e.id]?.exePath,
              task: _task('emu:${e.id}'),
              services: s,
              refresh: _refresh,
            ),
          ),
        if (missing.isNotEmpty)
          Text('${os == HostOs.android ? 'Windows' : 'Android'} only: ${missing.map((e) => e.name).join(', ')}',
              style: theme.textTheme.bodySmall),
        if (firmware.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Official firmware', style: theme.textTheme.titleMedium),
          Text('Downloaded straight from ${firmware.first.vendor}.', style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final fw in firmware)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.system_update_alt),
                      const SizedBox(width: 12),
                      Expanded(child: Text('${fw.name} (${fw.fileName})', style: theme.textTheme.titleSmall)),
                      FilledButton.tonal(
                        onPressed: _task('fw:${fw.id}').running
                            ? null
                            : () => runTask(_task('fw:${fw.id}'), _refresh,
                                (onStatus) => s.installer.fetchFirmware(fw, onStatus: onStatus)),
                        child: const Text('Download'),
                      ),
                    ]),
                    TaskStatus(task: _task('fw:${fw.id}'), services: s, refresh: _refresh),
                  ]),
                ),
              ),
            ),
        ],
        if (files.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text('Files only you can provide', style: theme.textTheme.titleMedium),
          Text(
            'These come from your own console. Console Cabinet checks them and puts them in place, '
            'but never downloads them.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          for (final f in files)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: UserFileTile(file: f, services: s),
            ),
        ],
      ]),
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
    final theme = Theme.of(context);
    final e = emulator;
    final isInstalled = installedVersion != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(e.name, style: theme.textTheme.titleSmall)),
                  if (e.experimental) ...[
                    const SizedBox(width: 8),
                    const Chip(label: Text('Experimental'), visualDensity: VisualDensity.compact),
                  ],
                ]),
                Text(
                  [
                    if (e.license.isNotEmpty) e.license,
                    if (isInstalled) 'Installed ${installedVersion!.isEmpty ? '' : installedVersion}',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ]),
            ),
            if (exePath != null)
              IconButton(
                tooltip: 'Launch',
                icon: const Icon(Icons.play_arrow),
                onPressed: () => services.installer.launch(exePath!),
              ),
            if (e.homepage != null)
              IconButton(
                tooltip: 'Project page',
                icon: const Icon(Icons.open_in_new),
                onPressed: () => services.installer.openPage(e.homepage!),
              ),
            FilledButton(
              onPressed: task.running
                  ? null
                  : () => runTask(task, refresh,
                      (onStatus) => services.installer.installEmulator(e, onStatus: onStatus)),
              child: Text(isInstalled ? 'Update' : 'Install'),
            ),
          ]),
          if (e.notes != null) ...[
            const SizedBox(height: 6),
            Text(e.notes!, style: theme.textTheme.bodySmall),
          ],
          TaskStatus(task: task, services: services, refresh: refresh),
        ]),
      ),
    );
  }
}
