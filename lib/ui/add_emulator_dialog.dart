import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/catalog.dart';
import '../services/native_bridge.dart';
import 'cc_widgets.dart';
import 'theme.dart';

/// Adds (or edits) an emulator or other launcher the catalog doesn't have:
/// a program on Windows, an installed app on Android. It can play any
/// consoles the user ticks, so a console is never stuck without one.
/// Returns the saved emulator, or null when cancelled or deleted.
Future<UserEmulator?> showAddEmulator(BuildContext context, AppServices services,
    {Console? console, UserEmulator? editing}) {
  return showDialog<UserEmulator>(
    context: context,
    builder: (_) => _AddEmulatorDialog(services: services, console: console, editing: editing),
  );
}

class _AddEmulatorDialog extends StatefulWidget {
  const _AddEmulatorDialog({required this.services, this.console, this.editing});
  final AppServices services;
  final Console? console;
  final UserEmulator? editing;

  @override
  State<_AddEmulatorDialog> createState() => _AddEmulatorDialogState();
}

class _AddEmulatorDialogState extends State<_AddEmulatorDialog> {
  final os = HostOs.current;
  late final _name = TextEditingController(text: widget.editing?.name ?? '');
  late final _exe = TextEditingController(text: widget.editing?.exe ?? '');
  late final _args = TextEditingController(text: (widget.editing?.args ?? const ['{rom}']).map(_quote).join(' '));
  late final _activity = TextEditingController(text: widget.editing?.activity ?? '');
  late final _action = TextEditingController(text: widget.editing?.action ?? 'android.intent.action.VIEW');
  late final _data = TextEditingController(text: widget.editing?.data ?? '{rom_saf}');
  late final _extras = TextEditingController(
      text: (widget.editing?.extras ?? const {}).entries.map((e) => '${e.key}=${e.value}').join('\n'));
  late String? _package = widget.editing?.package;
  late String? _appLabel = widget.editing?.name;
  late AndroidHandoff _handoff = widget.editing?.handoff ?? AndroidHandoff.documentLink;
  late bool _clearTask = widget.editing?.clearTask ?? false;
  late final Set<String> _consoles = {...?widget.editing?.consoleIds, if (widget.console != null) widget.console!.id};
  bool _advanced = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _exe, _args, _activity, _action, _data, _extras]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _quote(String a) => a.contains(' ') ? '"$a"' : a;

  /// Splits an argument line like a shell would: spaces separate, quotes group.
  static List<String> _split(String line) {
    final out = <String>[];
    final buf = StringBuffer();
    var quoted = false;
    var any = false;
    for (final ch in line.split('')) {
      if (ch == '"') {
        quoted = !quoted;
        any = true;
      } else if (ch.trim().isEmpty && !quoted) {
        if (any) out.add(buf.toString());
        buf.clear();
        any = false;
      } else {
        buf.write(ch);
        any = true;
      }
    }
    if (any) out.add(buf.toString());
    return out;
  }

  Future<void> _browseExe() async {
    final f = await FilePicker.pickFile(dialogTitle: 'Choose the emulator program');
    final path = f?.path;
    if (path == null) return;
    setState(() {
      _exe.text = path;
      if (_name.text.trim().isEmpty) {
        final base = path.split(RegExp(r'[\\/]')).last;
        _name.text = base.replaceFirst(RegExp(r'\.(exe|bat|cmd)$', caseSensitive: false), '');
      }
    });
  }

  Future<void> _pickApp() async {
    final app = await showDialog<InstalledApp>(context: context, builder: (_) => const _AppPicker());
    if (app == null) return;
    setState(() {
      _package = app.package;
      _appLabel = app.label;
      if (_name.text.trim().isEmpty) _name.text = app.label;
    });
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Give it a name.');
    if (_consoles.isEmpty) return setState(() => _error = 'Tick at least one console it plays.');
    if (os == HostOs.windows && _exe.text.trim().isEmpty) return setState(() => _error = 'Choose its program file.');
    if (os == HostOs.android && _package == null) return setState(() => _error = 'Choose the app.');
    final extras = <String, String>{
      for (final line in _extras.text.split('\n'))
        if (line.contains('=')) line.substring(0, line.indexOf('=')).trim(): line.substring(line.indexOf('=') + 1).trim(),
    }..remove('');
    final args = _split(_args.text);
    Navigator.pop(
      context,
      UserEmulator(
        id: widget.editing?.id ?? UserEmulator.newId(),
        name: name,
        os: os,
        consoleIds: _consoles.toList(),
        exe: os == HostOs.windows ? _exe.text.trim() : null,
        args: args.isEmpty ? const ['{rom}'] : args,
        package: _package,
        activity: _activity.text.trim().isEmpty ? null : _activity.text.trim(),
        handoff: _handoff,
        action: _handoff == AndroidHandoff.custom ? _action.text.trim() : null,
        data: _handoff == AndroidHandoff.custom ? _data.text.trim() : null,
        extras: _handoff == AndroidHandoff.custom ? extras : const {},
        clearTask: _clearTask,
      ),
    );
  }

  Future<void> _delete() async {
    final u = widget.editing;
    if (u == null) return;
    await widget.services.saveUserEmulator(u, remove: true);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final consoles = sortConsoles(widget.services.catalog.consoles, widget.services.settings.consoleSort);
    final hint = CcType.body(10.5, color: Cc.mute);
    final windows = <Widget>[
      CcField('Program', _exe,
          hint: r'C:\Emulators\MyEmu\myemu.exe',
          suffix: IconButton(icon: const Icon(Icons.folder_open, size: 18), onPressed: _browseExe, tooltip: 'Browse')),
      const SizedBox(height: 12),
      CcField('Arguments', _args, hint: '{rom}'),
      const SizedBox(height: 4),
      Text('{rom} becomes the game file. Example: -f -g {rom}', style: hint),
    ];
    final android = <Widget>[
      TrackedText('APP', style: CcType.label(10, color: Cc.dim)),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: Text(_package == null ? 'None chosen' : '$_appLabel\n$_package',
              style: CcType.body(12, color: _package == null ? Cc.mute : Cc.fg)),
        ),
        CcButton(_package == null ? 'Choose app' : 'Change', _pickApp, height: 34, fontSize: 9.5),
      ]),
      const SizedBox(height: 14),
      TrackedText('HOW IT GETS THE GAME', style: CcType.label(10, color: Cc.dim)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final h in AndroidHandoff.values)
          CcButton(h.label, () => setState(() => _handoff = h), selected: _handoff == h, height: 32, fontSize: 9),
      ]),
      const SizedBox(height: 4),
      Text(
        switch (_handoff) {
          AndroidHandoff.documentLink =>
            'Like ES-DE\'s %ROMSAF%: most standalone emulators. Give the emulator access to your ROMs folder in its own settings first.',
          AndroidHandoff.providerLink =>
            'Like ES-DE\'s %ROMPROVIDER%: access is granted for the game. Single-file games only.',
          AndroidHandoff.openOnly => 'The app opens and you pick the game inside it.',
          AndroidHandoff.custom =>
            'Use the intent from the emulator\'s ES-DE rule. {rom} path, {rom_saf} storage link, {rom_uri} shared link.',
        },
        style: hint,
      ),
      if (_handoff != AndroidHandoff.openOnly) ...[
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _advanced = !_advanced),
            child: Text(_advanced || _handoff == AndroidHandoff.custom ? 'Hide details' : 'Activity and other details',
                style: CcType.body(11, color: Cc.accent)),
          ),
        ),
        if (_advanced || _handoff == AndroidHandoff.custom) ...[
          CcField('Activity (optional)', _activity, hint: '.EmulationActivity or com.example.EmulationActivity'),
          if (_handoff == AndroidHandoff.custom) ...[
            const SizedBox(height: 10),
            CcField('Action', _action, hint: 'android.intent.action.VIEW'),
            const SizedBox(height: 10),
            CcField('Data', _data, hint: '{rom_saf}'),
            const SizedBox(height: 10),
            TrackedText('EXTRAS · ONE NAME=VALUE PER LINE', style: CcType.label(10, color: Cc.dim)),
            const SizedBox(height: 6),
            TextField(
              controller: _extras,
              minLines: 2,
              maxLines: 5,
              style: CcType.body(12.5, color: Cc.fg),
              decoration: const InputDecoration(hintText: 'bootPath={rom_saf}'),
            ),
          ],
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Start fresh each time (clear its task)', style: CcType.body(11.5, color: Cc.dim))),
            CcToggle(_clearTask, (v) => setState(() => _clearTask = v), label: 'Start fresh each time'),
          ]),
        ],
      ],
    ];

    return CcDialog(
      kicker: widget.editing == null ? 'Add emulator' : 'Edit emulator',
      title: widget.editing?.name ?? (widget.console == null ? 'Your own emulator' : 'For ${widget.console!.name}'),
      body: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(
              os == HostOs.windows
                  ? 'Any emulator or launcher program. Console Cabinet starts it with the game, like the built-in ones.'
                  : 'Any installed emulator or launcher app. Console Cabinet hands it the game, like ES-DE does.',
              style: CcType.body(12, color: Cc.dim),
            ),
            const SizedBox(height: 14),
            CcField('Name', _name, hint: 'Emulator name'),
            const SizedBox(height: 12),
            ...(os == HostOs.windows ? windows : android),
            const SizedBox(height: 16),
            TrackedText('PLAYS', style: CcType.label(10, color: Cc.dim)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in consoles)
                CcButton(
                  c.shortName,
                  () => setState(() => _consoles.contains(c.id) ? _consoles.remove(c.id) : _consoles.add(c.id)),
                  selected: _consoles.contains(c.id),
                  height: 30,
                  fontSize: 9,
                ),
            ]),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: CcType.body(12, color: Cc.error)),
            ],
          ]),
        ),
      ),
      actions: [
        if (widget.editing != null) CcButton('Remove', _delete, height: 38, fontSize: 10),
        CcButton('Cancel', () => Navigator.pop(context), height: 38, fontSize: 10),
        CcButton('Save', _save, kind: CcButtonKind.accent, height: 38, fontSize: 10),
      ],
    );
  }
}

/// Lists installed apps (with a search box) to pick one as an emulator.
class _AppPicker extends StatefulWidget {
  const _AppPicker();

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  final _query = TextEditingController();
  late final Future<List<InstalledApp>> _apps = NativeBridge.installedApps();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CcDialog(
      kicker: 'Installed apps',
      title: 'Choose the emulator',
      body: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.55,
        child: Column(children: [
          CcField(null, _query, hint: 'Search', prefixIcon: Icons.search, onChanged: (_) => setState(() {})),
          const SizedBox(height: 10),
          Expanded(
            child: FutureBuilder<List<InstalledApp>>(
              future: _apps,
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: SizedBox(width: 120, child: TrackLine(null, height: 4)));
                final q = _query.text.trim().toLowerCase();
                final apps = snap.data!
                    .where((a) => q.isEmpty || a.label.toLowerCase().contains(q) || a.package.contains(q))
                    .toList();
                if (apps.isEmpty) return Center(child: Text('No apps found.', style: CcType.body(12, color: Cc.mute)));
                return ListView.builder(
                  itemCount: apps.length,
                  itemBuilder: (context, i) => InkWell(
                    onTap: () => Navigator.pop(context, apps[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(apps[i].label, style: CcType.body(13, color: Cc.fg)),
                        Text(apps[i].package, style: CcType.body(10.5, color: Cc.mute)),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
      actions: [CcButton('Cancel', () => Navigator.pop(context), height: 38, fontSize: 10)],
    );
  }
}
