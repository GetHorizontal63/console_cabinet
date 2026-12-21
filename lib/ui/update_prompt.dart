import 'dart:io';

import 'package:flutter/material.dart';

import '../romm/romm_models.dart' show formatBytes;
import '../services/app_updater.dart';
import 'cc_widgets.dart';
import 'theme.dart';

/// Shows the update dialog whenever [AppUpdater.prompt] turns on.
/// Ported from romm_to_esde_downloader's UpdatePrompt.
class UpdatePromptHost extends StatefulWidget {
  const UpdatePromptHost({super.key, required this.updater, required this.child});
  final AppUpdater updater;
  final Widget child;

  @override
  State<UpdatePromptHost> createState() => _UpdatePromptHostState();
}

class _UpdatePromptHostState extends State<UpdatePromptHost> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    widget.updater.addListener(_changed);
  }

  @override
  void dispose() {
    widget.updater.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!widget.updater.prompt || _open || !mounted) return;
    _open = true;
    showDialog<void>(context: context, builder: (_) => _UpdateDialog(widget.updater)).whenComplete(() {
      _open = false;
      if (widget.updater.prompt) widget.updater.dismiss();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog(this.u);
  final AppUpdater u;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  late final AppLifecycleListener _life;
  bool _allowed = true;

  @override
  void initState() {
    super.initState();
    // Re-read the permission when the user comes back from Android's "install unknown apps" screen.
    _life = AppLifecycleListener(onResume: _checkAllowed);
    widget.u.addListener(_changed);
    _checkAllowed();
  }

  @override
  void dispose() {
    _life.dispose();
    widget.u.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (!widget.u.prompt) {
      // Already gone when dismissed by tapping outside; never pop another route.
      if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
      return;
    }
    setState(() {});
  }

  Future<void> _checkAllowed() async {
    final ok = await widget.u.canInstall();
    if (mounted) setState(() => _allowed = ok);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final info = u.info;
    final later = CcButton('Later', u.dismiss, height: 38);
    switch (u.phase) {
      case UpdatePhase.available:
        return CcDialog(
          kicker: 'Console Cabinet',
          title: 'Update available',
          code: 'v${info?.version ?? ''}',
          body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Version ${info?.version} is out. You have ${u.currentVersion}.'
              '${(info?.sizeBytes ?? 0) > 0 ? ' Download size ${formatBytes(info!.sizeBytes)}.' : ''}',
              style: CcType.body(12, color: Cc.dim),
            ),
            if ((info?.notes ?? '').isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionRule("What's new", size: 11),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 220),
                child: SingleChildScrollView(
                  child: Text(info!.notes, style: CcType.body(11.5, color: Cc.dim)),
                ),
              ),
            ],
          ]),
          actions: [
            CcButton('Skip this version', u.skip, height: 38),
            later,
            CcButton('Update', u.download, kind: CcButtonKind.inverse, height: 38),
          ],
        );
      case UpdatePhase.downloading:
        final f = u.fraction;
        return CcDialog(
          kicker: 'Downloading',
          title: 'Version ${info?.version}',
          body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TrackLine(f, dot: true),
            const SizedBox(height: 8),
            Text(f == null ? 'Starting…' : '${(f * 100).toInt()}%', style: CcType.label(10.5, color: Cc.mute)),
          ]),
          actions: [CcButton('Hide', u.dismiss, height: 38)],
        );
      case UpdatePhase.ready:
        final android = Platform.isAndroid;
        return CcDialog(
          kicker: 'Downloaded',
          title: 'Ready to install',
          body: Text(
            !android
                ? 'Version ${info?.version} has downloaded. Console Cabinet will close, update itself and start again. '
                    'Your settings and downloads are kept.'
                : _allowed
                    ? 'Version ${info?.version} has downloaded. Android will ask you to confirm the update; '
                        'your settings and downloads are kept.'
                    : 'Android needs your OK for this app to install updates. Turn on "Allow from this source", '
                        'come back, then tap Install.',
            style: CcType.body(12, color: Cc.dim),
          ),
          actions: [
            later,
            CcButton(_allowed ? 'Install' : 'Allow installs', () async {
              if (await u.canInstall()) {
                await u.install();
              } else {
                await u.openInstallPermission();
              }
            }, kind: CcButtonKind.inverse, height: 38),
          ],
        );
      case UpdatePhase.failed:
        return CcDialog(
          kicker: 'App updates',
          title: 'Update failed',
          body: Text(u.message ?? 'Something went wrong.', style: CcType.body(12, color: Cc.error)),
          actions: [
            CcButton('Close', u.dismiss, height: 38),
            if (info != null) CcButton('Retry', u.download, kind: CcButtonKind.inverse, height: 38),
          ],
        );
      default:
        return CcDialog(
          kicker: 'App updates',
          title: 'Checking…',
          body: const TrackLine(null),
          actions: [later],
        );
    }
  }
}
