import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../services/file_validators.dart';
import '../services/user_file_importer.dart';
import '../ui/cc_widgets.dart';
import '../ui/theme.dart';

/// A key, BIOS or firmware dump the user provides from their own console.
class UserFileTile extends StatefulWidget {
  const UserFileTile({super.key, required this.file, required this.services});
  final UserFile file;
  final AppServices services;

  @override
  State<UserFileTile> createState() => _UserFileTileState();
}

class _UserFileTileState extends State<UserFileTile> {
  bool _busy = false;
  ImportReport? _report;

  Future<void> _pick() async {
    final uf = widget.file;
    String? path;
    if (uf.pickFolder) {
      path = await FilePicker.getDirectoryPath(dialogTitle: 'Select your ${uf.name} folder');
    } else {
      final file = await FilePicker.pickFile(dialogTitle: 'Select your ${uf.name}');
      path = file?.path;
    }
    if (path == null) return;
    setState(() => _busy = true);
    try {
      final report = await widget.services.importer.importFile(uf, path);
      if (mounted) setState(() => _report = report);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uf = widget.file;
    final r = _report;
    final mobile = MediaQuery.sizeOf(context).width < 840;
    final pick = _busy
        ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 1.5, color: Cc.accent))
        : CcButton(uf.pickFolder ? 'Select folder' : 'Select file', _pick,
            icon: uf.pickFolder ? Icons.folder_open : Icons.upload_file, height: 36, fontSize: 10);
    return Plate(
      edge: r?.validation.verdict == Verdict.ok,
      padding: EdgeInsets.all(mobile ? 14 : 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(uf.pickFolder ? Icons.folder_outlined : Icons.key_outlined, size: 20, color: Cc.accent),
          const SizedBox(width: 12),
          Expanded(child: TrackedText(uf.name.toUpperCase(), style: CcType.label(11.5, color: Cc.fg))),
          const SizedBox(width: 8),
          CcTag(uf.required ? 'Required' : 'Optional', muted: !uf.required),
        ]),
        const SizedBox(height: 8),
        Text(uf.description, style: CcType.body(11.5, color: Cc.text)),
        const SizedBox(height: 4),
        Text(uf.howToDump, style: CcType.body(10.5, color: Cc.mute)),
        const SizedBox(height: 12),
        Align(alignment: mobile ? Alignment.centerLeft : Alignment.centerRight, child: pick),
        if (r != null) ...[
          const SizedBox(height: 12),
          Container(height: 1, color: Cc.lineFaint),
          const SizedBox(height: 10),
          _VerdictLine(r.validation),
          for (final s in r.steps)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(s.done ? Icons.check : Icons.chevron_right, size: 16, color: s.done ? Cc.accent : Cc.mute),
                const SizedBox(width: 8),
                Expanded(child: Text('${s.emulatorName}: ${s.message}', style: CcType.body(11, color: Cc.dim))),
              ]),
            ),
        ],
      ]),
    );
  }
}

class _VerdictLine extends StatelessWidget {
  const _VerdictLine(this.v);
  final ValidationResult v;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (v.verdict) {
      Verdict.ok => (Icons.verified_outlined, Cc.accent),
      Verdict.warning => (Icons.warning_amber, Cc.warn),
      Verdict.invalid => (Icons.error_outline, Cc.error),
    };
    return Row(children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: 8),
      Expanded(child: Text(v.message, style: CcType.body(11.5, color: color))),
    ]);
  }
}
