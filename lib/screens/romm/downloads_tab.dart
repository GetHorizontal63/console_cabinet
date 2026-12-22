import 'package:flutter/material.dart';

import '../../romm/rom_download_queue.dart';
import '../../romm/romm_models.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// Active and finished RomM downloads.
class DownloadsTab extends StatelessWidget {
  const DownloadsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final q = context.downloads;
      final s = context.romm;
      final active = q.jobs.where((j) => j.active).toList();
      final running = active.where((j) => j.state == JobState.running).toList();
      final waiting = active.length - running.length;
      final finished = q.jobs.where((j) => !j.active).toList().reversed.toList();
      final jobs = [...active, ...finished];
      final summary = q.jobs.isEmpty
          ? 'Nothing queued'
          : [
              '${running.length} active',
              if (waiting > 0) '$waiting waiting',
              if (finished.isNotEmpty) '${finished.length} finished',
            ].join(' · ');
      final wide = isWide(context);
      final now = running.firstOrNull ?? active.firstOrNull;

      final buttons = [
        CcButton('Cancel all', active.isEmpty ? null : q.cancelAll, height: wide ? 36 : 44, fontSize: wide ? 10 : 9.5, expand: !wide),
        CcButton('Clear history', finished.isEmpty ? null : q.clearFinished,
            height: wide ? 36 : 44, fontSize: wide ? 10 : 9.5, expand: !wide),
      ];
      final list = jobs.isEmpty
          ? Padding(
              padding: const EdgeInsets.only(top: 40),
              child: Text('Nothing downloading. Pick a game from your library to get started.', style: CcType.body(13)),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final j in jobs)
                Padding(
                  padding: EdgeInsets.only(bottom: wide ? 10 : 8),
                  child: _JobRow(
                    j,
                    mobile: !wide,
                    onCancel: j.active ? () => q.cancel(j.rom.id) : null,
                    onRetry: j.state == JobState.failed || j.state == JobState.cancelled ? () => q.retry(j) : null,
                  ),
                ),
            ]);

      if (wide) {
        final size = MediaQuery.sizeOf(context);
        final side = DesktopPage.sideOf(context);
        final cover = now == null ? null : s.coverFor(now.rom);
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(width: side),
          // Tall portrait strip: the game downloading now.
          SizedBox(
            width: 200,
            child: Stack(fit: StackFit.expand, children: [
              const PortraitColumn(),
              if (cover != null)
                Padding(
                  padding: EdgeInsets.only(top: 110, bottom: size.height * 0.35),
                  child: FadeDown(from: 0.5, child: Opacity(opacity: 0.85, child: CoverArt(cover, alignment: Alignment.topCenter))),
                ),
              Positioned(
                left: 20,
                right: 20,
                top: size.height * 0.68,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  TrackedText(now == null ? 'IDLE' : 'NOW', style: CcType.kicker(8, color: Cc.fg)),
                  const SizedBox(height: 6),
                  TrackedText((now?.rom.name ?? 'Queue empty').toUpperCase(),
                      maxLines: 3, overflow: TextOverflow.ellipsis, style: CcType.label(13, color: Cc.fg)),
                  if (now != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      [
                        s.consoleById(now.consoleId)?.shortName ?? '',
                        if (now.progress != null) '${(now.progress! * 100).round()}%' else now.phase,
                      ].where((x) => x.isNotEmpty).join(' · '),
                      style: CcType.body(11, color: Cc.text),
                    ),
                  ],
                ]),
              ),
            ]),
          ),
          Expanded(
            child: DesktopPage(
              header: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: PageTitle('Downloads', code: 'DL-QUEUE ▾', second: summary, size: 50, maxLines: 1)),
                const SizedBox(width: 20),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(children: [buttons[0], const SizedBox(width: 10), buttons[1]]),
                ),
              ]),
              slivers: [SliverToBoxAdapter(child: list)],
            ),
          ),
        ]);
      }

      final top = MediaQuery.paddingOf(context).top;
      return Stack(children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Cc.accent, Cc.accent.withValues(alpha: 0)],
                stops: const [0, 0.6],
              ),
            ),
          ),
        ),
        ListView(padding: EdgeInsets.fromLTRB(18, top + 34, 18, MediaQuery.paddingOf(context).bottom + 24), children: [
          Padding(
            padding: const EdgeInsets.only(left: 1),
            child: PageTitle('Downloads', code: 'DL-QUEUE ▾', second: summary, size: 30, maxLines: 1),
          ),
          const SizedBox(height: 18),
          Row(children: [Expanded(child: buttons[0]), const SizedBox(width: 10), Expanded(child: buttons[1])]),
          const SizedBox(height: 20),
          list,
        ]),
      ]);
    });
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow(this.j, {required this.mobile, this.onCancel, this.onRetry});
  final RomJob j;
  final bool mobile;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;

  /// "Today 14:05", "Yesterday 09:12" or "12 Dec 2026".
  static String _when(DateTime? t) {
    if (t == null) return '';
    final now = DateTime.now();
    final day = DateTime(t.year, t.month, t.day);
    final today = DateTime(now.year, now.month, now.day);
    String two(int n) => n.toString().padLeft(2, '0');
    final clock = '${two(t.hour)}:${two(t.minute)}';
    if (day == today) return 'Today $clock';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday $clock';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${t.day} ${months[t.month - 1]} ${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final console = context.romm.consoleById(j.consoleId);
    final short = console?.shortName ?? '';
    final when = _when(j.finishedAt);
    final status = switch (j.state) {
      JobState.running => j.total > 0 ? '${j.phase} · ${formatBytes(j.done)} of ${formatBytes(j.total)}' : j.phase,
      JobState.queued => 'Waiting · $short',
      JobState.done => ['Done', short, if (j.total > 0) formatBytes(j.total), when].where((x) => x.isNotEmpty).join(' · '),
      JobState.failed => ['Failed', if (when.isNotEmpty) when, j.error ?? 'unknown error'].join(' · '),
      JobState.cancelled => [j.phase, if (when.isNotEmpty) when].join(' · '),
    };
    final statusColor = switch (j.state) {
      JobState.failed => Cc.error,
      JobState.running => Cc.fg,
      _ => Cc.dim,
    };
    final box = mobile ? 40.0 : 46.0;
    return Plate(
      edge: j.state == JobState.running,
      onTap: () => openGameById(context, j.rom.id),
      padding: EdgeInsets.symmetric(horizontal: mobile ? 12 : 16, vertical: mobile ? 12 : 14),
      child: Row(children: [
        Container(
          width: box,
          height: box,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(border: Border.all(color: Cc.fgA(0.15))),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: TrackedText(short.toUpperCase(), style: CcType.label(mobile ? 9 : 10, color: Cc.dim)),
          ),
        ),
        SizedBox(width: mobile ? 12 : 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TrackedText(j.rom.name.toUpperCase(),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.label(mobile ? 11.5 : 12.5, color: Cc.fg)),
            SizedBox(height: mobile ? 3 : 5),
            TrackedText(
              mobile ? status : status.toUpperCase(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: mobile ? CcType.body(10.5, color: statusColor) : CcType.kicker(8, color: statusColor),
            ),
            if (j.state == JobState.running) ...[
              SizedBox(height: mobile ? 6 : 8),
              TrackLine(j.progress),
            ],
          ]),
        ),
        if (onRetry != null) ...[
          const SizedBox(width: 12),
          CcIconBox(Icons.refresh, onRetry, tooltip: 'Download again', size: mobile ? 44 : 34),
        ],
        if (onCancel != null) ...[
          const SizedBox(width: 12),
          CcIconBox(Icons.close, onCancel, tooltip: 'Cancel', size: mobile ? 44 : 34),
        ],
      ]),
    );
  }
}
