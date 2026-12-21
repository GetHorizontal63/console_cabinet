import 'package:flutter/material.dart';

import '../../romm/rom_download_queue.dart';
import '../../romm/romm_models.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// Active and finished RomM downloads.
/// Ported from romm_to_esde_downloader's DownloadsScreen.
class DownloadsTab extends StatelessWidget {
  const DownloadsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final q = context.downloads;
      final active = q.jobs.where((j) => j.active).toList();
      final finished = q.jobs.where((j) => !j.active).toList().reversed.toList();
      final t = Theme.of(context).textTheme;
      return SafeArea(
        bottom: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            child: Row(children: [
              Expanded(
                  child: Text('Downloads', maxLines: 1, overflow: TextOverflow.ellipsis, style: t.headlineMedium)),
              if (active.length > 1)
                TextButton(onPressed: q.cancelAll, child: const Text('Cancel all')),
              if (finished.isNotEmpty) TextButton(onPressed: q.clearFinished, child: const Text('Clear finished')),
            ]),
          ),
          Expanded(
            child: q.jobs.isEmpty
                ? const EmptyState('Nothing downloading. Pick a game from your library to get started.',
                    icon: Icons.download)
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (active.isNotEmpty)
                      Text('Active (${active.length})', style: t.labelLarge?.copyWith(color: Xb.textDim)),
                    for (final j in active) _DownloadRow(j, onCancel: () => q.cancel(j.rom.id)),
                    if (finished.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text('Finished', style: t.labelLarge?.copyWith(color: Xb.textDim)),
                      ),
                    for (final j in finished) _DownloadRow(j),
                  ]),
          ),
        ]),
      );
    });
  }
}

class _DownloadRow extends StatelessWidget {
  const _DownloadRow(this.j, {this.onCancel});
  final RomJob j;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final console = context.romm.consoleById(j.consoleId);
    final (icon, tint) = switch (j.state) {
      JobState.running => (Icons.download, Xb.greenGlow),
      JobState.queued => (Icons.hourglass_top, Xb.textDim),
      JobState.done => (Icons.check_circle, Xb.greenBright),
      JobState.failed || JobState.cancelled => (Icons.error_outline, Xb.error),
    };
    final status = switch (j.state) {
      JobState.running =>
        j.total > 0 ? '${j.phase} · ${formatBytes(j.done)} / ${formatBytes(j.total)}' : j.phase,
      JobState.queued => 'Waiting · ${console?.shortName ?? ''}',
      JobState.done => 'Done · ${console?.shortName ?? ''}',
      JobState.failed => j.error ?? 'Failed',
      JobState.cancelled => 'Cancelled',
    };
    final t = Theme.of(context).textTheme;
    return Glass(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      onTap: () => openGameById(context, j.rom.id),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(6),
          decoration: const BoxDecoration(color: Xb.surfaceHi, borderRadius: tileRadius),
          child: Stack(fit: StackFit.expand, children: [
            if (console != null) ConsoleIcon(console),
            Align(
              alignment: Alignment.bottomRight,
              child: Container(
                decoration: const BoxDecoration(color: Color(0xCC101411), shape: BoxShape.circle),
                child: Icon(icon, size: 16, color: tint),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(j.rom.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
            Text(status,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(color: j.state == JobState.failed ? Xb.error : Xb.textDim)),
            if (j.state == JobState.running) ...[const SizedBox(height: 6), ProgressBar(j.progress)],
          ]),
        ),
        if (onCancel != null)
          IconButton(tooltip: 'Cancel', icon: const Icon(Icons.close, color: Xb.textDim), onPressed: onCancel),
      ]),
    );
  }
}
