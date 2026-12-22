import 'package:flutter/material.dart';

import '../app_services.dart';
import '../services/installer.dart';
import '../ui/cc_widgets.dart';
import '../ui/theme.dart';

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
    if (t.running) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TrackLine(t.progress, dot: true),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(child: TrackedText(t.status.toUpperCase(), style: CcType.label(9.5, color: Cc.mute))),
            if (t.progress != null)
              TrackedText('${(t.progress! * 100).toInt()}%', style: CcType.label(9.5, color: Cc.accent)),
          ]),
        ]),
      );
    }
    if (t.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(t.error!, style: CcType.body(11.5, color: Cc.error)),
      );
    }
    final o = t.outcome;
    if (o == null) return const SizedBox.shrink();

    Widget? action;
    if (o.kind == OutcomeKind.apkReady && o.path != null) {
      action = CcButton('Install', () => runTask(t, refresh, (_) => services.installer.openApk(o.path!)),
          kind: CcButtonKind.accent, height: 32, fontSize: 9.5);
    } else if (o.kind == OutcomeKind.link && o.url != null) {
      action = CcButton('Open', () => services.installer.openPage(o.url!),
          trailingIcon: Icons.open_in_new, height: 32, fontSize: 9.5);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        const TargetDot(size: 10, glow: false),
        const SizedBox(width: 10),
        Expanded(child: Text(o.message, style: CcType.body(11.5, color: Cc.dim))),
        if (action != null) ...[const SizedBox(width: 10), action],
      ]),
    );
  }
}
