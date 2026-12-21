import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../services/file_validators.dart';
import '../services/user_file_importer.dart';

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
      path = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Select your ${uf.name} folder');
    } else {
      final res = await FilePicker.platform.pickFiles(dialogTitle: 'Select your ${uf.name}');
      path = res?.files.single.path;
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
    final theme = Theme.of(context);
    final r = _report;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(uf.pickFolder ? Icons.folder_outlined : Icons.key_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text(uf.name, style: theme.textTheme.titleSmall)),
            Chip(
              label: Text(uf.required ? 'Required' : 'Optional'),
              visualDensity: VisualDensity.compact,
            ),
          ]),
          const SizedBox(height: 6),
          Text(uf.description),
          Text(uf.howToDump, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: _busy
                ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : OutlinedButton.icon(
                    onPressed: _pick,
                    icon: const Icon(Icons.upload_file),
                    label: Text(uf.pickFolder ? 'Select folder' : 'Select file'),
                  ),
          ),
          if (r != null) ...[
            const Divider(),
            _VerdictLine(r.validation),
            for (final s in r.steps)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(s.done ? Icons.check : Icons.arrow_right, size: 18),
                  const SizedBox(width: 6),
                  Expanded(child: Text('${s.emulatorName}: ${s.message}')),
                ]),
              ),
          ],
        ]),
      ),
    );
  }
}

class _VerdictLine extends StatelessWidget {
  const _VerdictLine(this.v);
  final ValidationResult v;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (v.verdict) {
      Verdict.ok => (Icons.verified, scheme.primary),
      Verdict.warning => (Icons.warning_amber, scheme.tertiary),
      Verdict.invalid => (Icons.error_outline, scheme.error),
    };
    return Row(children: [
      Icon(icon, color: color, size: 18),
      const SizedBox(width: 6),
      Expanded(child: Text(v.message, style: TextStyle(color: color))),
    ]);
  }
}
