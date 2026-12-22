import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../services/esde.dart';
import '../../services/storage_access.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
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
    final dir = await FilePicker.getDirectoryPath(dialogTitle: 'Choose your ROMs folder');
    if (dir == null) return;
    await s.store.setRomsRoot(dir);
    await s.settingsChanged();
  }

  Future<void> _useDefault() async {
    final s = context.romm;
    await StorageAccess.ensure();
    // ES-DE's settings are readable now that storage access is granted.
    s.store.esdeRomsRoot ??= await EsDe.romDirectory();
    if (!s.store.romsRootFromEsde) await s.store.setRomsRoot(s.store.romsRoot);
    await s.settingsChanged();
  }

  void _continue() => Navigator.of(context).pop(true);

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final s = context.romm;
      final chosen = s.store.hasRomsRoot;
      final wide = isWide(context);

      final folder = Plate(
        edge: chosen,
        padding: EdgeInsets.all(wide ? 20 : 14),
        child: Row(children: [
          Icon(Icons.folder_outlined, size: wide ? 30 : 24, color: chosen ? Cc.accent : Cc.faint),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TrackedText('ROMS FOLDER', style: CcType.label(10, color: Cc.mute)),
              const SizedBox(height: 4),
              Text(chosen ? s.store.romsRoot : 'Not selected',
                  style: CcType.title(wide ? 14 : 12.5), maxLines: 2, overflow: TextOverflow.ellipsis),
              if (!chosen) ...[
                const SizedBox(height: 2),
                Text('Suggested: ${s.store.romsRoot}', style: CcType.body(11, color: Cc.mute)),
              ],
            ]),
          ),
          const SizedBox(width: 12),
          CcButton(chosen ? 'Change' : 'Choose', _pick, icon: Icons.folder_open, height: 38),
        ]),
      );

      final layout = <Widget>[
        SectionRule('Folder layout', size: wide ? 13 : 11),
        const SizedBox(height: 10),
        for (final c in sortConsoles(s.consoles, context.services.settings.consoleSort))
          Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cc.lineFaint))),
            child: Row(children: [
              ConsoleIcon(c, size: 22),
              const SizedBox(width: 12),
              Expanded(child: TrackedText(c.shortName.toUpperCase(), style: CcType.label(11, color: Cc.fg))),
              Flexible(
                flex: 2,
                child: Text(s.folderFor(c),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: CcType.body(11, color: Cc.mute)),
              ),
            ]),
          ),
      ];

      final intro = Text(
        'Pick your emulation ROMs folder (for example Internal/ROMs). Each console gets its own ES-DE '
        'system folder, so PSP games land in ROMs/psp. If ES-DE is set up, its ROMs folder is used. '
        'You can point any console at a different folder later in Profile → Consoles.',
        style: CcType.body(wide ? 12.5 : 11.5, color: Cc.dim),
      );

      final continueButton = CcButton(
        'Continue',
        chosen ? _continue : null,
        kind: CcButtonKind.inverse,
        trailingIcon: Icons.keyboard_double_arrow_right,
        expand: !wide,
        height: wide ? 44 : 46,
      );

      if (wide) {
        final w = DesktopWidth.widthFor(MediaQuery.sizeOf(context).width); // the content column, not the window
        final left = (w * 0.12).clamp(40.0, 220.0).toDouble();
        return PushedFrame(
          active: ShellTab.profile,
          child: Stack(children: [
            Positioned(left: left, top: 0, bottom: 0, width: 160, child: const PortraitColumn(strength: 0.6)),
            Positioned.fill(
              child: ListView(
                padding: EdgeInsets.fromLTRB(left + 220, 130, 40, 100),
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        const PageTitle('Where do your ROMs live?', code: 'STORAGE ▾', size: 44),
                        const SizedBox(height: 14),
                        intro,
                        const SizedBox(height: 26),
                        folder,
                        if (!chosen) ...[
                          const SizedBox(height: 12),
                          Row(children: [
                            Flexible(child: CcButton('Use ${s.store.romsRoot}', _useDefault, height: 36, fontSize: 10)),
                          ]),
                        ],
                        const SizedBox(height: 22),
                        Row(children: [continueButton]),
                        if (chosen) ...[
                          const SizedBox(height: 34),
                          ...layout,
                        ],
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          ]),
        );
      }

      final top = MediaQuery.paddingOf(context).top;
      return PushedFrame(
        active: ShellTab.profile,
        action: continueButton,
        child: ListView(
          padding: EdgeInsets.fromLTRB(18, top + 28, 18, PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
          children: [
            const PageTitle('Where do your ROMs live?', size: 28),
            const SizedBox(height: 12),
            intro,
            const SizedBox(height: 18),
            folder,
            if (!chosen) ...[
              const SizedBox(height: 10),
              CcButton('Use ${s.store.romsRoot}', _useDefault, height: 38, fontSize: 10, expand: true),
            ],
            if (chosen) ...[
              const SizedBox(height: 24),
              ...layout,
            ],
          ],
        ),
      );
    });
  }
}
