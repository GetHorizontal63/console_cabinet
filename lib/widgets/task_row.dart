import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/installer.dart';

/// Progress of one install or download, as shown in lists.
class TaskState {
  String status = '';
  double? progress;
  bool running = false;
  String? error;
  InstallOutcome? outcome;

  bool get done => outcome != null;
}

/// Runs an install action and keeps [TaskState] up to date.
Future<void> runTask(TaskState t, VoidCallback refresh,
    Future<InstallOutcome> Function(StatusCallback onStatus) action) async {
  t
    ..running = true
    ..error = null
    ..outcome = null
    ..status = 'Starting…'
    ..progress = null;
  refresh();
  try {
    t.outcome = await action((status, progress) {
      t
        ..status = status
        ..progress = progress;
      refresh();
    });
  } catch (e) {
    t.error = e.toString().replaceFirst('Bad state: ', '');
  } finally {
    t.running = false;
    refresh();
  }
}

/// Status line plus a follow-up button (Install APK, Open store) when needed.
class TaskStatus extends StatelessWidget {
  const TaskStatus({super.key, required this.task, required this.services, required this.refresh});
  final TaskState task;
  final AppServices services;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final t = task;
    final scheme = Theme.of(context).colorScheme;
    if (t.running) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          LinearProgressIndicator(value: t.progress),
          const SizedBox(height: 4),
          Text(t.status, style: Theme.of(context).textTheme.bodySmall),
        ]),
      );
    }
    if (t.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(t.error!, style: TextStyle(color: scheme.error)),
      );
    }
    final o = t.outcome;
    if (o == null) return const SizedBox.shrink();

    Widget? action;
    if (o.kind == OutcomeKind.apkReady && o.path != null) {
      action = FilledButton.tonal(
        onPressed: () => runTask(t, refresh, (_) => services.installer.openApk(o.path!)),
        child: const Text('Install'),
      );
    } else if (o.kind == OutcomeKind.link && o.url != null) {
      action = FilledButton.tonal(
        onPressed: () => services.installer.openPage(o.url!),
        child: const Text('Open'),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Icon(Icons.check_circle, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(o.message, style: Theme.of(context).textTheme.bodySmall)),
        if (action != null) ...[const SizedBox(width: 8), action],
      ]),
    );
  }
}
