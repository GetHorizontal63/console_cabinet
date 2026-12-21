import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../romm/romm_store.dart';
import '../../ui/romm_widgets.dart';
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
      if (c == null) return const Scaffold(body: EmptyState('Unknown console'));
      final cfg = s.store.console(c.id);
      final esde = s.defaultFolder(c);
      if (!_folderInit) {
        _folderInit = true;
        _folder.text = cfg.folderName ?? esde;
      }
      final defaultUnzip = c.romm?.unzip ?? false;
      final unzip = s.unzipFor(c);
      final matched = s.platformFor(c);
      final t = Theme.of(context).textTheme;

      Future<void> pickFolder() async {
        final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Folder for ${c.name} games');
        if (dir == null) return;
        await _save(cfg..customDir = dir);
      }

      return Scaffold(
        body: ListView(padding: EdgeInsets.zero, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Xb.green.withValues(alpha: 0.16), Colors.transparent],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const BackButton(),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(c.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: c.name.length > 20 ? t.titleLarge : t.headlineMedium),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text('Console settings', style: TextStyle(color: Xb.textDim)),
                  ),
                ]),
              ),
            ),
          ),
          ToggleRow('Show this console', 'Hide it from Home and Library', cfg.enabled,
              (v) => _save(cfg..enabled = v)),
          const SettingsHeader('Download folder'),
          SettingsCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Current: ${s.folderFor(c)}', style: t.titleSmall),
              const SizedBox(height: 12),
              if (cfg.customDir == null) ...[
                Text('Sub-folder inside your ROMs folder', style: t.bodySmall?.copyWith(color: Xb.textDim)),
                const SizedBox(height: 6),
                ValueListenableBuilder(
                  valueListenable: _folder,
                  builder: (context, value, _) {
                    final text = value.text.trim();
                    final changed = text != (cfg.folderName ?? esde);
                    return TextField(
                      controller: _folder,
                      onChanged: (v) {
                        final clean = v.replaceAll(RegExp(r'[/\\]'), '');
                        if (clean != v) {
                          _folder.value = TextEditingValue(
                              text: clean, selection: TextSelection.collapsed(offset: clean.length));
                        }
                      },
                      decoration: InputDecoration(
                        helperText: 'ES-DE default: $esde',
                        suffixIcon: changed
                            ? TextButton(
                                onPressed: () =>
                                    _save(cfg..folderName = text.isEmpty || text == esde ? null : text),
                                child: const Text('Save'),
                              )
                            : null,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                XbSecondaryButton('Use a different folder', pickFolder, icon: Icons.folder_open),
              ] else ...[
                Text('This console uses its own folder: ${cfg.customDir}',
                    style: t.bodySmall?.copyWith(color: Xb.textDim)),
                const SizedBox(height: 8),
                Row(children: [
                  XbSecondaryButton('Change', pickFolder, icon: Icons.folder_open),
                  const SizedBox(width: 8),
                  TextButton(onPressed: () => _save(cfg..customDir = null), child: const Text('Use ROMs folder')),
                ]),
              ],
            ]),
          ),
          const SettingsHeader('Archives'),
          ToggleRow(
            'Unzip after download',
            'Extract .zip and .7z files. ${defaultUnzip ? 'On' : 'Off'} by default for ${c.shortName}.',
            unzip,
            (v) => _save(cfg..unzip = v == defaultUnzip ? null : v),
          ),
          if (unzip) ...[
            ToggleRow('Delete archive after extracting', 'Saves space; turn off to keep the original .zip',
                cfg.deleteArchiveAfterExtract, (v) => _save(cfg..deleteArchiveAfterExtract = v)),
            ToggleRow(
              'Extract into a folder per game',
              'Puts single-file games in $esde/<game name>/ too. Games with several files always get their own folder.',
              cfg.extractIntoGameFolder,
              (v) => _save(cfg..extractIntoGameFolder = v),
            ),
          ],
          const SettingsHeader('RomM platform'),
          SettingsCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  'Matched to: ${matched == null ? 'nothing' : '${matched.name} (${matched.slug}, ${matched.romCount} games)'}',
                  style: t.titleSmall),
              Text(cfg.platformIdOverride == null ? 'Matched automatically by slug' : 'Chosen manually',
                  style: t.bodySmall?.copyWith(color: Xb.textDim)),
              const SizedBox(height: 8),
              PopupMenuButton<int>(
                tooltip: 'Choose platform',
                onSelected: (id) => _save(cfg..platformIdOverride = id < 0 ? null : id),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: -1, child: Text('Automatic')),
                  const PopupMenuDivider(),
                  for (final p in [...s.platforms]..sort((a, b) => a.name.compareTo(b.name)))
                    PopupMenuItem(value: p.id, child: Text('${p.name} · ${p.romCount}')),
                ],
                child: const IgnorePointer(
                  child: XbSecondaryButton('Choose platform', null, icon: Icons.arrow_drop_down),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 32),
        ]),
      );
    });
  }
}
