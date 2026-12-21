import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/storage_access.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// First-run choice of the ROMs folder. Each console gets an ES-DE style sub-folder.
/// Ported from romm_to_esde_downloader's StorageSetupScreen.
class StorageSetupScreen extends StatefulWidget {
  const StorageSetupScreen({super.key});

  @override
  State<StorageSetupScreen> createState() => _StorageSetupScreenState();
}

class _StorageSetupScreenState extends State<StorageSetupScreen> {
  Future<void> _pick() async {
    final s = context.romm;
    await StorageAccess.ensure();
    final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Choose your ROMs folder');
    if (dir == null) return;
    await s.store.setRomsRoot(dir);
    await s.settingsChanged();
  }

  Future<void> _useDefault() async {
    final s = context.romm;
    await StorageAccess.ensure();
    await s.store.setRomsRoot(s.store.romsRoot);
    await s.settingsChanged();
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final chosen = s.store.hasRomsRoot;
      final t = Theme.of(context).textTheme;
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 24),
              Text('Where do your ROMs live?', style: t.headlineMedium),
              const SizedBox(height: 8),
              Text(
                'Pick your emulation ROMs folder (for example Internal/ROMs). Each console gets its own ES-DE style '
                'sub-folder, so PSP games land in ROMs/psp. You can point any console at a different folder later '
                'in Profile → Consoles.',
                style: t.bodyMedium?.copyWith(color: Xb.textDim),
              ),
              const SizedBox(height: 20),
              Glass(
                child: Row(children: [
                  Icon(Icons.folder, size: 32, color: chosen ? Xb.greenBright : Xb.textFaint),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('ROMs folder', style: t.labelMedium?.copyWith(color: Xb.textDim)),
                      Text(chosen ? s.store.romsRoot : 'Not selected (suggested: ${s.store.romsRoot})',
                          style: t.titleMedium),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  XbSecondaryButton(chosen ? 'Change' : 'Choose', _pick, icon: Icons.folder_open),
                ]),
              ),
              if (!chosen)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextButton(onPressed: _useDefault, child: Text('Use ${s.store.romsRoot}')),
                ),
              if (chosen) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 8),
                  child: Text('Folder layout', style: t.titleMedium),
                ),
                Expanded(
                  child: ListView(children: [
                    for (final c in s.consoles)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          ConsoleIcon(c, size: 24),
                          const SizedBox(width: 12),
                          Expanded(child: Text(c.shortName)),
                          Flexible(
                            flex: 2,
                            child: Text(s.folderFor(c),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.end,
                                style: t.bodySmall?.copyWith(color: Xb.textDim)),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ] else
                const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: XbButton('Continue', chosen ? () => Navigator.of(context).pop(true) : null, expand: true),
              ),
            ]),
          ),
        ),
      );
    });
  }
}
