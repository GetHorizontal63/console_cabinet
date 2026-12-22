import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../services/pc_library.dart';
import 'cc_widgets.dart';
import 'romm_widgets.dart';
import 'theme.dart';

/// Asks where [s] lives. Returns once a folder is saved, the store is marked
/// unused, or the dialog is dismissed (asked again next time).
Future<void> askPcStoreFolder(BuildContext context, PcLibrary pc, PcStore s, {bool notFound = false}) async {
  String? problem;
  while (context.mounted) {
    final msg = problem;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => CcDialog(
        kicker: s.label,
        title: notFound ? '${s.label} not found' : s.folderLabel,
        body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (notFound)
            Text("It isn't in the usual place on this PC. Choose its folder, or skip it if you don't use ${s.label}.",
                style: CcType.body(12, color: Cc.dim)),
          if (notFound) const SizedBox(height: 8),
          Text(s.folderHelp, style: CcType.body(11.5, color: Cc.mute)),
          if (msg != null) ...[
            const SizedBox(height: 10),
            Text(msg, style: CcType.body(11.5, color: Cc.error)),
          ],
        ]),
        actions: [
          CcButton("I don't use ${s.label}", () => Navigator.pop(ctx, 'skip'), height: 38, fontSize: 10),
          CcButton('Choose folder', () => Navigator.pop(ctx, 'pick'),
              kind: CcButtonKind.inverse, icon: Icons.folder_open, height: 38, fontSize: 10),
        ],
      ),
    );
    if (choice == 'skip') {
      await pc.skip(s);
      return;
    }
    if (choice != 'pick') return;
    final dir = await FilePicker.getDirectoryPath(dialogTitle: s.folderLabel);
    if (dir == null) return;
    if (PcLibrary.validFolder(s, dir)) {
      await pc.setFolder(s, dir);
      return;
    }
    problem = s == PcStore.steam ? 'No steamapps folder in $dir.' : "Can't open $dir.";
  }
}

/// Profile (Windows): where each PC store lives, with Change / Set folder.
class PcStoreSettings extends StatelessWidget {
  const PcStoreSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final pc = context.services.pc;
    return ListenableBuilder(
      listenable: pc,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, s) in PcStore.values.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          _block(context, pc, s, header: i == 0 ? 'PC game stores' : null),
        ],
      ]),
    );
  }

  Widget _block(BuildContext context, PcLibrary pc, PcStore s, {String? header}) {
    final st = pc.state(s);
    final n = pc.games.where((g) => g.store == s).length;
    final err = pc.errors[s];
    return SettingBlock(
      header: header,
      title: s.label,
      subtitle: switch (st) {
        PcStoreState.found => err ?? '${pc.folder(s)} · $n game${n == 1 ? '' : 's'}',
        PcStoreState.missing => 'Folder not set',
        PcStoreState.skipped => 'Not used',
      },
      subtitleColor: err != null ? Cc.error : (st == PcStoreState.missing ? Cc.warn : null),
      trailing: CcButton(st == PcStoreState.found ? 'Change' : 'Set folder', () async {
        await askPcStoreFolder(context, pc, s);
        await pc.scan();
      }, height: 32, fontSize: 9.5),
    );
  }
}
