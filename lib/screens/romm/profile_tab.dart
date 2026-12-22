import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../services/app_updater.dart';
import '../../services/catalog_service.dart';
import '../../services/storage_access.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/pc_store_settings.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// RomM profile (stats, RetroAchievements) plus every app setting: appearance,
/// ROMs folder, library options, app updates, emulator folder, catalog, consoles.
class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key, required this.onConnect, required this.onSignedOut});
  final VoidCallback onConnect;
  final VoidCallback onSignedOut;

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  String? _raMsg;
  bool _raBusy = false;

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

  Future<void> _editRa() async {
    final s = context.romm;
    final user = s.user;
    if (user == null) return;
    final ctl = TextEditingController(text: user.raUsername ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => CcDialog(
        kicker: 'Profile',
        title: 'RetroAchievements',
        body: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('RomM pulls your unlocks from RetroAchievements. Link your username, then sync to refresh progress.',
                style: CcType.body(12)),
            const SizedBox(height: 16),
            CcField('RetroAchievements username', ctl, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v.trim())),
          ]),
        ),
        actions: [
          CcButton('Cancel', () => Navigator.pop(ctx), height: 38, fontSize: 10),
          CcButton('Save', () => Navigator.pop(ctx, ctl.text.trim()), kind: CcButtonKind.accent, height: 38, fontSize: 10),
        ],
      ),
    );
    ctl.dispose();
    if (name == null || name == (user.raUsername ?? '')) return;
    await _raAction(() => s.client!.setRaUsername(user.id, name), 'Saved', "Couldn't save");
  }

  Future<void> _syncRa() async {
    final s = context.romm;
    final user = s.user;
    if (user == null) return;
    await _raAction(() => s.client!.refreshAchievements(user.id), 'Achievements synced', 'Sync failed');
  }

  Future<void> _pickRomsRoot() async {
    final s = context.romm;
    await StorageAccess.ensure();
    final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Choose your ROMs folder');
    if (dir == null) return;
    await s.store.setRomsRoot(dir);
    await s.settingsChanged();
  }

  Future<void> _pickInstallRoot() async {
    final settings = context.services.settings;
    final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Where should emulators be installed?');
    if (dir == null) return;
    await settings.setInstallRoot(dir);
    if (mounted) setState(() {});
  }

  Future<void> _refreshCatalog() async {
    final services = context.services;
    try {
      await services.refreshCatalog();
    } catch (e) {
      if (mounted) showError(context, 'Refresh failed: $e');
    }
    if (mounted) setState(() {});
    await services.session.settingsChanged();
  }

  Future<void> _signOut() async {
    await context.services.signOut();
    widget.onSignedOut();
  }

  void _setAppearance({Colorway? colorway, AppearanceMode? mode}) {
    final settings = context.services.settings;
    if (colorway != null) settings.setColorway(colorway.name);
    if (mode != null) settings.setAppearance(mode.name);
    AppearanceController.instance.set(colorway: colorway, mode: mode);
  }

  /// Every settings block, in order. [mobile] blocks show » instead of buttons.
  List<Widget> _blocks(BuildContext context, {required bool mobile}) {
    final services = context.services;
    final s = services.session;
    final user = s.user;
    final u = services.updater;
    final origin = switch (services.loaded.origin) {
      CatalogOrigin.remote => 'latest from GitHub',
      CatalogOrigin.cached => 'last downloaded copy',
      CatalogOrigin.bundled => 'built into the app',
    };
    final updateText = switch (u.phase) {
      UpdatePhase.checking => 'Checking GitHub…',
      UpdatePhase.upToDate => "You're on the latest version",
      UpdatePhase.available => 'Version ${u.info?.version} is available',
      UpdatePhase.downloading => 'Downloading ${u.info?.version}…',
      UpdatePhase.ready => 'Version ${u.info?.version} is ready to install',
      UpdatePhase.failed => 'Update check failed: ${u.message}',
      UpdatePhase.idle => "Updates come from the project's GitHub releases",
    };
    final pending = u.phase == UpdatePhase.available || u.phase == UpdatePhase.ready;
    final updateBusy = u.phase == UpdatePhase.checking || u.phase == UpdatePhase.downloading;
    void updateAction() {
      if (pending) {
        u.reopen();
      } else {
        u.check(manual: true);
      }
    }

    Widget go(String label, VoidCallback? onTap) => mobile
        ? Icon(Icons.keyboard_double_arrow_right, size: 16, color: onTap == null ? Cc.faint : Cc.fg)
        : CcButton(label, onTap, height: 30, fontSize: 9.5);

    final ra = user?.raUsername;
    final raErr = _raMsg != null && (_raMsg!.startsWith("Couldn't") || _raMsg!.startsWith('Sync failed'));
    final mode = AppearanceController.instance.mode;
    final way = AppearanceController.instance.colorway;

    return [
      if (s.connected)
        SettingBlock(
          header: 'RetroAchievements',
          title: ra ?? 'Not linked',
          subtitle: _raMsg ?? (ra == null ? 'Link your username to track unlocks' : 'Linked · unlocks sync through RomM'),
          subtitleColor: _raMsg == null ? null : (raErr ? Cc.error : Cc.accent),
          onTap: mobile && !_raBusy ? _editRa : null,
          trailing: go(ra == null ? 'Link' : 'Change', _raBusy ? null : _editRa),
        ),
      SettingBlock(
        header: 'Storage',
        title: 'ROMs folder',
        subtitle: s.store.romsRootFromEsde
            ? '${s.store.romsRoot} · from ES-DE'
            : s.store.hasRomsRoot ? s.store.romsRoot : 'Not set: using ${s.store.romsRoot}',
        subtitleColor: s.store.hasRomsRoot ? null : Cc.warn,
        onTap: mobile ? _pickRomsRoot : null,
        trailing: go('Change', _pickRomsRoot),
      ),
      if (HostOs.current == HostOs.windows)
        SettingBlock(
          header: 'Storage',
          title: 'Emulator install folder',
          subtitle: services.settings.installRoot,
          onTap: mobile ? _pickInstallRoot : null,
          trailing: go('Change', _pickInstallRoot),
        ),
      if (HostOs.current == HostOs.android)
        ListenableBuilder(
          listenable: services.companion,
          builder: (context, _) {
            final c = services.companion;
            final second = c.secondScreen;
            return SettingBlock(
              header: 'Second screen',
              title: second == null
                  ? 'One screen found'
                  : 'Two screens · ${second.width}×${second.height} second display',
              subtitle: second == null
                  ? 'On two-screen devices (AYN Thor, Retroid Pocket DS) Console Cabinet shows game details on the '
                      'second screen and hands it to emulators for DS, 3DS and Wii U games.'
                  : 'Game details show on the second screen while you browse and play. DS, 3DS and Wii U games '
                      '(and any game set to it on its page) give it to the emulator instead.',
              trailing: second == null
                  ? go('Check again', c.refresh)
                  : CcToggle(services.settings.useSecondScreen, (v) async {
                      await c.setEnabled(v);
                      if (mounted) setState(() {});
                    }, label: 'Use the second screen'),
            );
          },
        ),
      if (HostOs.current == HostOs.windows) const PcStoreSettings(),
      if (HostOs.current == HostOs.windows)
        SettingBlock(
          header: 'Play',
          title: services.settings.playFullscreen ? 'Full screen' : 'Windowed',
          subtitle: 'How games start. Windowed keeps the game in the app with its details alongside. F11 switches while playing.',
          child: UnderlineTabs<bool>(
            size: 11,
            items: const [TabItem(false, 'Windowed'), TabItem(true, 'Full screen')],
            selected: services.settings.playFullscreen,
            onSelected: (v) async {
              await services.settings.setPlayFullscreen(v);
              if (mounted) setState(() {});
            },
          ),
        ),
      SettingBlock(
        header: 'Appearance',
        title: '${way.label} · ${mode.label}',
        subtitle: 'Saved on this device',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          UnderlineTabs<AppearanceMode>(
            size: 11,
            items: [for (final m in AppearanceMode.values) TabItem(m, m.label)],
            selected: mode,
            onSelected: (m) => _setAppearance(mode: m),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in Colorway.values) _Swatch(c, selected: c == way, onTap: () => _setAppearance(colorway: c)),
          ]),
        ]),
      ),
      SettingBlock(
        header: 'Library',
        title: 'Show unidentified games',
        subtitle: "Games RomM couldn't match to a metadata source",
        trailing: CcToggle(s.store.showUnidentified, (v) async {
          await s.store.setShowUnidentified(v);
          await s.settingsChanged();
        }, label: 'Show unidentified games'),
      ),
      SettingBlock(
        header: 'App updates',
        title: 'Version ${u.currentVersion}',
        subtitle: updateText,
        subtitleColor: u.phase == UpdatePhase.failed ? Cc.error : (pending ? Cc.accent : null),
        onTap: mobile && !updateBusy ? updateAction : null,
        trailing: go(pending ? 'View update' : 'Check now', updateBusy ? null : updateAction),
      ),
      SettingBlock(
        header: 'App updates',
        title: 'Watch for updates',
        subtitle: 'At launch, every 6 hours and when you return to the app',
        trailing: CcToggle(services.settings.checkUpdates, (v) async {
          await services.settings.setCheckUpdates(v);
          if (mounted) setState(() {});
        }, label: 'Watch for updates'),
      ),
      SettingBlock(
        header: 'Catalog',
        title: 'Catalog from ${services.catalog.updated}',
        subtitle: 'Source: $origin',
        onTap: mobile ? _refreshCatalog : null,
        trailing: go('Refresh', _refreshCatalog),
      ),
      if (s.connected)
        SettingBlock(
          header: 'Consoles',
          title: '${s.consoles.length} consoles',
          subtitle: 'Folders, archives and RomM platform per console',
          onTap: mobile ? () => push(context, const ConsolesListScreen()) : null,
          trailing: go('Manage', () => push(context, const ConsolesListScreen())),
        ),
      SettingBlock(
        header: 'About',
        title: 'Console Cabinet ${u.currentVersion}',
        subtitle: "Emulators come from their developers' official releases, and firmware only where the console "
            'maker publishes it. Console Cabinet never downloads games, keys or BIOS files from the internet: '
            'those come from consoles you own, or from your own RomM server.',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    return ListenableBuilder(
      listenable: Listenable.merge([services.session, services.updater, AppearanceController.instance]),
      builder: (context, _) {
        final s = services.session;
        final user = s.user;
        final wide = isWide(context);
        final name = s.connected ? (user?.username ?? 'Offline') : 'Profile';
        final meta = s.connected
            ? [
                if (user != null && user.role.isNotEmpty) user.role[0].toUpperCase() + user.role.substring(1),
                if (s.serverVersion != null && s.serverVersion!.isNotEmpty) 'RomM ${s.serverVersion}',
                s.store.serverUrl,
              ].join(' · ')
            : 'Not connected to a RomM server.';
        final stats = [
          ('${user?.totalEarned ?? 0}', 'Achievements'),
          ('${user?.masteredGames ?? 0}', 'Mastered'),
          ('${user?.raProgress.length ?? 0}', wide ? 'Games played' : 'Played'),
        ];
        final buttons = s.connected
            ? [
                CcButton(_raBusy ? 'Syncing…' : 'Sync achievements',
                    _raBusy || user?.raUsername == null ? null : _syncRa,
                    kind: CcButtonKind.inverse, height: wide ? 36 : 44, fontSize: wide ? 10 : 9.5, expand: !wide),
                CcButton('Sign out', _signOut, height: wide ? 36 : 44, fontSize: wide ? 10 : 9.5),
              ]
            : [
                CcButton('Connect to RomM', widget.onConnect,
                    kind: CcButtonKind.accent, height: wide ? 36 : 44, fontSize: wide ? 10 : 9.5, expand: !wide),
              ];
        final portrait = Stack(fit: StackFit.expand, children: [
          const PortraitColumn(grey: true),
          Center(child: Avatar(name, s.connected ? s.avatarUrl() : null, size: wide ? 210 : 120)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Cc.bg.withValues(alpha: 0), Cc.bg],
                stops: const [0.55, 1],
              ),
            ),
          ),
        ]);
        final blocks = _blocks(context, mobile: !wide);

        if (wide) {
          return DesktopPage(
            header: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              SizedBox.square(
                dimension: 118,
                child: DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: Cc.lineFaint)),
                  child: Center(child: Avatar(name, s.connected ? s.avatarUrl() : null, size: 104)),
                ),
              ),
              const SizedBox(width: 28),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CodeLabel('RomM ${s.serverVersion ?? ''} ▾'),
                  const SizedBox(height: 8),
                  Row(children: [
                    Flexible(
                      child: TrackedText(name.toUpperCase(),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.display(48, spacing: 0.14)),
                    ),
                    const SizedBox(width: 14),
                    const TargetDot(),
                  ]),
                  const SizedBox(height: 8),
                  Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.body(12.5)),
                ]),
              ),
              if (s.connected) ...[
                const SizedBox(width: 24),
                Wrap(spacing: 36, children: [for (final (v, l) in stats) StatBlock(v, l)]),
              ],
              const SizedBox(width: 32),
              Row(children: [buttons[0], if (buttons.length > 1) ...[const SizedBox(width: 10), buttons[1]]]),
            ]),
            slivers: [
              SliverToBoxAdapter(
                child: LayoutBuilder(builder: (context, box) {
                  final gw = box.maxWidth;
                  final cols = gw >= 1500 ? 3 : 2;
                  const gap = 32.0;
                  final cell = (gw - gap * (cols - 1)) / cols;
                  return Wrap(spacing: gap, runSpacing: 22, children: [
                    for (final b in blocks)
                      SizedBox(
                        width: b is SettingBlock && (b.header == 'Appearance' || b.header == 'About') ? gw : cell,
                        child: b,
                      ),
                  ]);
                }),
              ),
            ],
          );
        }

        final top = MediaQuery.paddingOf(context).top;
        return ListView(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24), children: [
          SizedBox(
            height: top + 300,
            child: Stack(children: [
              Positioned(left: 0, right: 0, top: top + 200, height: 1, child: ColoredBox(color: Cc.lineFaint)),
              Positioned(left: 18, top: 0, width: 120, height: top + 290, child: portrait),
              Positioned(
                left: 156,
                right: 18,
                top: top + 140,
                child: Row(children: [
                  Flexible(
                    child: TrackedText(name.toUpperCase(),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.display(22, spacing: 0.12)),
                  ),
                  const SizedBox(width: 10),
                  const TargetDot(size: 12),
                ]),
              ),
              Positioned(left: 156, right: 18, top: top + 212, child: Text(meta, maxLines: 3, style: CcType.body(11))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (s.connected) ...[
                const SizedBox(height: 16),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  for (final (v, l) in stats) StatBlock(v, l, size: 26),
                ]),
              ],
              const SizedBox(height: 24),
              Row(children: [
                Expanded(child: buttons[0]),
                if (buttons.length > 1) ...[const SizedBox(width: 10), buttons[1]],
              ]),
              const SizedBox(height: 30),
              for (final b in blocks) Padding(padding: const EdgeInsets.only(bottom: 18), child: b),
            ]),
          ),
        ]);
      },
    );
  }
}

/// One colourway swatch; the chosen one gets a ring.
class _Swatch extends StatelessWidget {
  const _Swatch(this.c, {required this.selected, required this.onTap});
  final Colorway c;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: c.label,
        child: Semantics(
          selected: selected,
          button: true,
          label: c.label,
          child: InkWell(
            onTap: onTap,
            child: Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(border: Border.all(color: selected ? Cc.fg : Colors.transparent, width: 2)),
              child: ColoredBox(color: c.accentFor(Cc.brightness)),
            ),
          ),
        ),
      );
}

/// Every console with its folder, archive handling and RomM platform.
class ConsolesListScreen extends StatelessWidget {
  const ConsolesListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final wide = isWide(context);
      final top = MediaQuery.paddingOf(context).top;
      final side = wide ? (MediaQuery.sizeOf(context).width * 0.17).clamp(40.0, 300.0).toDouble() : 18.0;
      return PushedFrame(
        active: ShellTab.profile,
        child: ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 140 : top + 30, side,
              wide ? 100 : PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
          children: [
            PageTitle('Consoles', code: 'CFG-CON ▾', second: 'Folders, archives, RomM platform', size: wide ? 44 : 28),
            SizedBox(height: wide ? 36 : 24),
            for (final c in sortConsoles(s.consoles, context.services.settings.consoleSort))
              () {
                final cfg = s.store.console(c.id);
                final p = s.platformFor(c);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Opacity(
                    opacity: cfg.enabled ? 1 : 0.5,
                    child: Plate(
                      onTap: () => openConsoleSettings(context, c),
                      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
                      child: Row(children: [
                        ConsoleIcon(c, size: 32),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            TrackedText(c.name.toUpperCase(), style: CcType.label(11.5, color: Cc.fg)),
                            const SizedBox(height: 3),
                            Text(
                              [
                                s.folderFor(c),
                                s.unzipFor(c) ? 'Unzip' : 'Keep archives',
                                p == null ? 'Not on server' : 'RomM: ${p.name}',
                                if (!cfg.enabled) 'Hidden',
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: CcType.body(11, color: Cc.dim),
                            ),
                          ]),
                        ),
                        Icon(Icons.keyboard_double_arrow_right, size: 16, color: Cc.fg),
                      ]),
                    ),
                  ),
                );
              }(),
          ],
        ),
      );
    });
  }
}
