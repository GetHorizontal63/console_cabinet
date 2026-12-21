import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../services/app_updater.dart';
import '../../services/catalog_service.dart';
import '../../services/storage_access.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// RomM profile (stats, RetroAchievements) plus every app setting: ROMs
/// folder, library options, app updates, emulator folder, catalog, consoles.
/// Ported from romm_to_esde_downloader's ProfileScreen.
class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key, required this.onConnect, required this.onSignedOut});
  final VoidCallback onConnect;
  final VoidCallback onSignedOut;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  final _ra = TextEditingController();
  String? _raFor;
  String? _raMsg;
  bool _raBusy = false;

  @override
  void dispose() {
    _ra.dispose();
    super.dispose();
  }

  Future<void> _raAction(Future<void> Function() work, String ok, String failPrefix) async {
    final s = context.romm;
    setState(() => _raBusy = true);
    try {
      await work();
      s.setUser(await s.client!.me());
      _raMsg = ok;
    } catch (e) {
      _raMsg = '$failPrefix: $e';
    }
    if (mounted) setState(() => _raBusy = false);
  }

  Future<void> _pickRomsRoot() async {
    final s = context.romm;
    await StorageAccess.ensure();
    final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Choose your ROMs folder');
    if (dir == null) return;
    await s.store.setRomsRoot(dir);
    await s.settingsChanged();
  }

  Future<void> _pickInstallRoot() async {
    final settings = context.services.settings;
    final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Where should emulators be installed?');
    if (dir == null) return;
    await settings.setInstallRoot(dir);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    return ListenableBuilder(
      listenable: Listenable.merge([services.session, services.updater]),
      builder: (context, _) {
        final s = services.session;
        final user = s.user;
        if (_raFor != user?.raUsername) {
          _raFor = user?.raUsername;
          _ra.text = user?.raUsername ?? '';
        }
        final t = Theme.of(context).textTheme;
        final origin = switch (services.loaded.origin) {
          CatalogOrigin.remote => 'latest from GitHub',
          CatalogOrigin.cached => 'last downloaded copy',
          CatalogOrigin.bundled => 'built into the app',
        };

        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Xb.green.withValues(alpha: 0.30), Colors.transparent],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: s.connected
                    ? Column(children: [
                        Row(children: [
                          Avatar(user?.username ?? '?', s.avatarUrl(), size: 72),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(user?.username ?? 'Offline',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: t.headlineMedium),
                              Text(
                                [
                                  if (user != null && user.role.isNotEmpty)
                                    user.role[0].toUpperCase() + user.role.substring(1),
                                  if (s.serverVersion != null && s.serverVersion!.isNotEmpty) 'RomM ${s.serverVersion}',
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: t.bodySmall?.copyWith(color: Xb.textDim),
                              ),
                              Text(s.store.serverUrl,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.bodySmall?.copyWith(color: Xb.textFaint)),
                            ]),
                          ),
                        ]),
                        const SizedBox(height: 18),
                        Row(children: [
                          Expanded(child: _Stat('${user?.totalEarned ?? 0}', 'Achievements')),
                          const SizedBox(width: 10),
                          Expanded(child: _Stat('${user?.masteredGames ?? 0}', 'Mastered')),
                          const SizedBox(width: 10),
                          Expanded(child: _Stat('${user?.raProgress.length ?? 0}', 'Games played')),
                        ]),
                      ])
                    : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Profile & settings', style: t.headlineMedium),
                        const SizedBox(height: 8),
                        Text('Not connected to a RomM server.', style: t.bodyMedium?.copyWith(color: Xb.textDim)),
                        const SizedBox(height: 12),
                        XbButton('Connect to RomM', widget.onConnect, icon: Icons.dns),
                      ]),
              ),
            ),
          ),

          if (s.connected) ...[
            const SettingsHeader('RetroAchievements'),
            SettingsCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('RomM pulls your unlocks from RetroAchievements. Link your username, then sync to refresh progress.',
                    style: t.bodySmall?.copyWith(color: Xb.textDim)),
                const SizedBox(height: 10),
                TextField(
                  controller: _ra,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'RetroAchievements username'),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  XbButton(
                    'Save',
                    _raBusy || user == null || _ra.text.trim() == (user.raUsername ?? '')
                        ? null
                        : () => _raAction(() => s.client!.setRaUsername(user.id, _ra.text.trim()), 'Saved',
                            "Couldn't save"),
                  ),
                  XbSecondaryButton(
                    _raBusy ? 'Syncing…' : 'Sync achievements',
                    _raBusy || user?.raUsername == null
                        ? null
                        : () => _raAction(
                            () => s.client!.refreshAchievements(user!.id), 'Achievements synced', 'Sync failed'),
                    icon: Icons.refresh,
                  ),
                ]),
                if (_raMsg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_raMsg!,
                        style: t.bodySmall?.copyWith(
                            color: _raMsg!.startsWith("Couldn't") || _raMsg!.startsWith('Sync failed')
                                ? Xb.error
                                : Xb.greenBright)),
                  ),
              ]),
            ),
          ],

          const SettingsHeader('Storage'),
          SettingsCard(
            onTap: _pickRomsRoot,
            child: Row(children: [
              const Icon(Icons.folder, color: Xb.greenBright),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ROMs folder', style: t.titleSmall),
                  Text(
                    s.store.hasRomsRoot ? s.store.romsRoot : 'Not set: using ${s.store.romsRoot}. Tap to choose.',
                    style: t.bodySmall?.copyWith(color: Xb.textDim),
                  ),
                ]),
              ),
              Text('Change', style: t.labelLarge?.copyWith(color: Xb.greenBright)),
            ]),
          ),
          if (HostOs.current == HostOs.windows) ...[
            const SizedBox(height: 10),
            SettingsCard(
              onTap: _pickInstallRoot,
              child: Row(children: [
                const Icon(Icons.apps, color: Xb.greenBright),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Emulator install folder', style: t.titleSmall),
                    Text(services.settings.installRoot, style: t.bodySmall?.copyWith(color: Xb.textDim)),
                  ]),
                ),
                Text('Change', style: t.labelLarge?.copyWith(color: Xb.greenBright)),
              ]),
            ),
          ],

          const SettingsHeader('Library'),
          ToggleRow(
            'Show unidentified games',
            "Games RomM couldn't match to IGDB, ScreenScraper or another metadata source are hidden by default.",
            s.store.showUnidentified,
            (v) async {
              await s.store.setShowUnidentified(v);
              await s.settingsChanged();
            },
          ),

          const SettingsHeader('App updates'),
          _UpdatesCard(services.updater),
          ToggleRow('Check for updates on launch', 'Shows a prompt when a newer version is published.',
              services.settings.checkUpdates, (v) async {
            await services.settings.setCheckUpdates(v);
            if (mounted) setState(() {});
          }),

          const SettingsHeader('Catalog'),
          SettingsCard(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Catalog from ${services.catalog.updated}', style: t.titleSmall),
                  Text('Source: $origin', style: t.bodySmall?.copyWith(color: Xb.textDim)),
                ]),
              ),
              IconButton(
                tooltip: 'Refresh catalog',
                icon: const Icon(Icons.refresh),
                onPressed: () async {
                  try {
                    await services.refreshCatalog();
                  } catch (e) {
                    if (context.mounted) showError(context, 'Refresh failed: $e');
                  }
                  if (mounted) setState(() {});
                  await s.settingsChanged();
                },
              ),
            ]),
          ),

          if (s.connected) ...[
            const SettingsHeader('Consoles'),
            for (final c in s.consoles) _ConsoleRow(c),
          ],

          const SettingsHeader('About'),
          SettingsCard(
            child: Text(
              "Console Cabinet ${services.updater.currentVersion}. Emulators come from their developers' official "
              'releases, and firmware only where the console maker publishes it. Console Cabinet never downloads '
              'games, keys or BIOS files from the internet: those come from consoles you own, or from your own '
              'RomM server.',
              style: t.bodySmall?.copyWith(color: Xb.textDim),
            ),
          ),

          if (s.connected)
            Padding(
              padding: const EdgeInsets.all(16),
              child: XbSecondaryButton('Sign out', () async {
                await services.signOut();
                widget.onSignedOut();
              }, icon: Icons.logout, expand: true),
            ),
        ]);
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Glass(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.headlineMedium),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: Xb.textDim)),
      ]),
    );
  }
}

class _UpdatesCard extends StatelessWidget {
  const _UpdatesCard(this.u);
  final AppUpdater u;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final v = u.info?.version;
    final text = switch (u.phase) {
      UpdatePhase.checking => 'Checking GitHub…',
      UpdatePhase.upToDate => "You're on the latest version.",
      UpdatePhase.available => 'Version $v is available.',
      UpdatePhase.downloading => 'Downloading $v…',
      UpdatePhase.ready => 'Version $v is ready to install.',
      UpdatePhase.failed => 'Update check failed: ${u.message}',
      UpdatePhase.idle => "Updates come from the project's GitHub releases.",
    };
    final pending = u.phase == UpdatePhase.available || u.phase == UpdatePhase.ready;
    return SettingsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Version ${u.currentVersion}', style: t.titleSmall),
        Text(text, style: t.bodySmall?.copyWith(color: u.phase == UpdatePhase.failed ? Xb.error : Xb.textDim)),
        const SizedBox(height: 10),
        XbSecondaryButton(
          pending ? 'View update' : 'Check for updates',
          u.phase == UpdatePhase.checking || u.phase == UpdatePhase.downloading
              ? null
              : () {
                  if (pending) {
                    u.reopen();
                  } else {
                    u.check(manual: true);
                  }
                },
          icon: Icons.refresh,
        ),
      ]),
    );
  }
}

class _ConsoleRow extends StatelessWidget {
  const _ConsoleRow(this.c);
  final Console c;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final cfg = s.store.console(c.id);
    final p = s.platformFor(c);
    final t = Theme.of(context).textTheme;
    return InkWell(
      onTap: () => openConsoleSettings(context, c),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Opacity(opacity: cfg.enabled ? 1 : 0.35, child: ConsoleIcon(c, size: 32)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: t.titleSmall?.copyWith(color: cfg.enabled ? Xb.text : Xb.textFaint)),
              Text(
                [
                  s.folderFor(c),
                  s.unzipFor(c) ? 'Unzip' : 'Keep archives',
                  p == null ? 'Not on server' : 'RomM: ${p.name}',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(color: Xb.textDim),
              ),
            ]),
          ),
          const Icon(Icons.keyboard_arrow_right, color: Xb.textFaint),
        ]),
      ),
    );
  }
}
