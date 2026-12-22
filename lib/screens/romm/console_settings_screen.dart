import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../romm/romm_store.dart';
import '../../services/game_launcher.dart';
import '../../ui/add_emulator_dialog.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// Per-console download settings: visibility, folder, archives, RomM platform.
/// Ported from romm_to_esde_downloader's ConsoleSettingsScreen.
class ConsoleSettingsScreen extends StatefulWidget {
  const ConsoleSettingsScreen({super.key, required this.consoleId});
  final String consoleId;

  @override
  State<ConsoleSettingsScreen> createState() => _ConsoleSettingsScreenState();
}

class _ConsoleSettingsScreenState extends State<ConsoleSettingsScreen> {
  final _folder = TextEditingController();
  bool _folderInit = false;

  @override
  void dispose() {
    _folder.dispose();
    super.dispose();
  }

  Future<void> _save(ConsoleConfig cfg) async {
    final s = context.romm;
    await s.store.saveConsole(cfg);
    await s.settingsChanged();
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final c = s.consoleById(widget.consoleId);
      if (c == null) return const PushedFrame(active: ShellTab.consoles, child: EmptyState('Unknown console'));
      final cfg = s.store.console(c.id);
      final esde = s.defaultFolder(c);
      if (!_folderInit) {
        _folderInit = true;
        _folder.text = cfg.folderName ?? esde;
      }
      final defaultUnzip = c.romm?.unzip ?? false;
      final unzip = s.unzipFor(c);
      final matched = s.platformFor(c);
      final all = s.platformsFor(c);
      final wide = isWide(context);

      Future<void> pickFolder() async {
        final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Folder for ${c.name} games');
        if (dir == null) return;
        await _save(cfg..customDir = dir);
      }

      final show = SettingBlock(
        header: 'Visibility',
        title: 'Show this console',
        subtitle: 'Hide it from Home and Library',
        trailing: CcToggle(cfg.enabled, (v) => _save(cfg..enabled = v), label: 'Show this console'),
      );

      final folder = SettingBlock(
        header: 'Download folder',
        title: 'Current folder',
        subtitle: s.folderFor(c),
        child: cfg.customDir == null
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ValueListenableBuilder(
                  valueListenable: _folder,
                  builder: (context, value, _) {
                    final text = value.text.trim();
                    final changed = text != (cfg.folderName ?? esde);
                    return CcField(
                      'Sub-folder inside your ROMs folder',
                      _folder,
                      hint: esde,
                      onChanged: (v) {
                        final clean = v.replaceAll(RegExp(r'[/\\]'), '');
                        if (clean != v) {
                          _folder.value =
                              TextEditingValue(text: clean, selection: TextSelection.collapsed(offset: clean.length));
                        }
                      },
                      suffix: changed
                          ? Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: CcButton('Save',
                                  () => _save(cfg..folderName = text.isEmpty || text == esde ? null : text),
                                  kind: CcButtonKind.accent, height: 30, fontSize: 9.5),
                            )
                          : null,
                    );
                  },
                ),
                const SizedBox(height: 6),
                Text('ES-DE default: $esde', style: CcType.body(10.5, color: Cc.mute)),
                const SizedBox(height: 10),
                Row(children: [CcButton('Use a different folder', pickFolder, icon: Icons.folder_open, height: 36)]),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('This console uses its own folder.', style: CcType.body(11, color: Cc.dim)),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  CcButton('Change', pickFolder, icon: Icons.folder_open, height: 36),
                  CcButton('Use ROMs folder', () => _save(cfg..customDir = null), height: 36),
                ]),
              ]),
      );

      final archives = Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        SettingBlock(
          header: 'Archives',
          title: 'Unzip after download',
          subtitle: 'Extract .zip and .7z files. ${defaultUnzip ? 'On' : 'Off'} by default for ${c.shortName}.',
          trailing: CcToggle(unzip, (v) => _save(cfg..unzip = v == defaultUnzip ? null : v),
              label: 'Unzip after download'),
        ),
        if (unzip) ...[
          const SizedBox(height: 8),
          SettingBlock(
            title: 'Delete archive after extracting',
            subtitle: 'Saves space; turn off to keep the original .zip',
            trailing: CcToggle(cfg.deleteArchiveAfterExtract, (v) => _save(cfg..deleteArchiveAfterExtract = v),
                label: 'Delete archive after extracting'),
          ),
          const SizedBox(height: 8),
          SettingBlock(
            title: 'Extract into a folder per game',
            subtitle:
                'Puts single-file games in $esde/<game name>/ too. Games with several files always get their own folder.',
            trailing: CcToggle(cfg.extractIntoGameFolder, (v) => _save(cfg..extractIntoGameFolder = v),
                label: 'Extract into a folder per game'),
          ),
        ],
      ]);

      final platform = SettingBlock(
        header: all.length > 1 ? 'RomM platforms · ${all.length}' : 'RomM platform',
        title: matched == null ? 'Not matched' : all.map((x) => x.name).toSet().join(' + '),
        subtitle: matched == null
            ? 'No RomM platform matches. Choose one.'
            : '${all.map((x) => '${x.fsSlug} (${x.romCount})').join(', ')} · ${s.romCountFor(c)} games · '
                '${cfg.platformIdOverride == null ? 'every matching folder, found automatically' : 'chosen manually'}',
        subtitleColor: matched == null ? Cc.warn : null,
        trailing: PopupMenuButton<int>(
          tooltip: 'Choose platform',
          color: Cc.raised,
          onSelected: (id) => _save(cfg..platformIdOverride = id < 0 ? null : id),
          itemBuilder: (_) => [
            PopupMenuItem(value: -1, child: TrackedText('AUTOMATIC', style: CcType.label(11, color: Cc.fg))),
            const PopupMenuDivider(),
            for (final p in [...s.platforms]..sort((a, b) => a.name.compareTo(b.name)))
              PopupMenuItem(
                  value: p.id,
                  child: Text('${p.name} · ${p.fsSlug} · ${p.romCount}', style: CcType.body(12, color: Cc.fg))),
          ],
          child: IgnorePointer(
            child: CcButton(wide ? 'Choose platform' : 'Choose', () {}, trailingIcon: Icons.arrow_drop_down, height: 36),
          ),
        ),
      );

      final boxArt = SettingBlock(
        header: 'Box art',
        title: 'Cover shape · ${cfg.coverShape.label}',
        subtitle: 'How ${c.shortName} covers are shaped in game grids. Grid cells stay square and each cover '
            'fits inside, so consoles with different shapes still line up.',
        child: UnderlineTabs<CoverShape>(
          size: 11,
          items: [for (final v in CoverShape.values) TabItem(v, v.label)],
          selected: cfg.coverShape,
          onSelected: (v) => _save(cfg..coverShape = v),
        ),
      );

      final services = context.services;
      final os = HostOs.current;
      final emus = services.catalog.emulatorsFor(c, os);
      final playing = GameLauncher(services).emulatorFor(c);
      final chosen = services.settings.emulatorFor(c.id);
      final emulator = SettingBlock(
        header: 'Emulator',
        title: playing?.name ?? 'None for ${os.label}',
        subtitle: playing == null
            ? 'No built-in emulator plays ${c.shortName} on ${os.label} yet. Add your own below.'
            : chosen == null
                ? 'Games start in ${playing.name} automatically. A game can use a different one from its page.'
                : 'Chosen here. Games start in ${playing.name}. A game can use a different one from its page.',
        subtitleColor: playing == null ? Cc.warn : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (emus.length >= 2) ...[
            UnderlineTabs<String>(
              size: 11,
              items: [
                const TabItem('', 'Automatic'),
                for (final e in emus) TabItem(e.id, e.name),
              ],
              selected: chosen != null && emus.any((e) => e.id == chosen) ? chosen : '',
              onSelected: (id) async {
                await services.settings.setEmulatorFor(c.id, id.isEmpty ? null : id);
                if (mounted) setState(() {});
              },
            ),
            const SizedBox(height: 10),
          ],
          CcButton('Add emulator', () async {
            final u = await showAddEmulator(context, services, console: c);
            if (u == null) return;
            await services.saveUserEmulator(u);
            await services.settings.setEmulatorFor(c.id, u.id);
            if (mounted) setState(() {});
          }, icon: Icons.add, height: 34, fontSize: 9.5),
        ]),
      );

      if (wide) {
        final w = DesktopWidth.widthFor(MediaQuery.sizeOf(context).width); // the content column, not the window
        final left = (w * 0.08).clamp(40.0, 160.0).toDouble();
        return PushedFrame(
          active: ShellTab.consoles,
          child: ListView(padding: EdgeInsets.fromLTRB(left, 130, 40, 100), children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: PageTitle(c.name.toUpperCase(),
                    code: '${c.id.toUpperCase()} · CFG ▾', second: 'Console settings', size: c.name.length > 24 ? 38 : 50),
              ),
              const SizedBox(width: 20),
              ConsoleIcon(c, size: 64),
            ]),
            const SizedBox(height: 34),
            LayoutBuilder(builder: (context, box) {
              final gw = box.maxWidth.clamp(0.0, 1100.0).toDouble();
              final half = (gw - 24) / 2;
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: gw,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: half,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        show,
                        const SizedBox(height: 26),
                        emulator,
                        const SizedBox(height: 26),
                        folder,
                      ]),
                    ),
                    const SizedBox(width: 24),
                    SizedBox(
                      width: half,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        archives,
                        const SizedBox(height: 26),
                        platform,
                        const SizedBox(height: 26),
                        boxArt,
                      ]),
                    ),
                  ]),
                ),
              );
            }),
            const SizedBox(height: 20),
            CodeLabel('FOLDER · ${s.folderFor(c)}'),
          ]),
        );
      }

      final top = MediaQuery.paddingOf(context).top;
      return PushedFrame(
        active: ShellTab.consoles,
        child: ListView(
          padding: EdgeInsets.fromLTRB(18, top + 28, 18, PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: PageTitle(c.name.toUpperCase(),
                    second: 'Console settings', size: c.name.length > 18 ? 22 : 30),
              ),
              const SizedBox(width: 12),
              ConsoleIcon(c, size: 40),
            ]),
            const SizedBox(height: 22),
            show,
            const SizedBox(height: 20),
            emulator,
            const SizedBox(height: 20),
            folder,
            const SizedBox(height: 20),
            archives,
            const SizedBox(height: 20),
            platform,
            const SizedBox(height: 20),
            boxArt,
          ],
        ),
      );
    });
  }
}
