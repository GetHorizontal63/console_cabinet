import 'catalog.dart';

/// How a user-added Android app is handed the game. The presets follow the
/// ways ES-DE's own Android launch rules pass a game.
enum AndroidHandoff {
  /// VIEW intent with a storage document link (ES-DE's %ROMSAF%); what most
  /// standalone emulators take.
  documentLink('Open the game file', 'android.intent.action.VIEW', '{rom_saf}'),

  /// VIEW intent with a link from Console Cabinet's own file provider
  /// (ES-DE's %ROMPROVIDER%), for apps that can't read storage links.
  providerLink('Open the game file (shared link)', 'android.intent.action.VIEW', '{rom_uri}'),

  /// Just open the app; the game is picked inside it.
  openOnly('Just open the app', null, null),

  /// Action, data and extras typed in by the user.
  custom('Custom intent', null, null);

  const AndroidHandoff(this.label, this.action, this.data);
  final String label;
  final String? action;
  final String? data;

  static AndroidHandoff byName(String? v) => values.where((h) => h.name == v).firstOrNull ?? documentLink;
}

/// An emulator, or any other launcher, the user added for one or more
/// consoles on this device: a program on Windows, an installed app on
/// Android. It is never downloaded or updated by Console Cabinet; it just
/// gets the game the same way catalog emulators do.
class UserEmulator {
  UserEmulator({
    required this.id,
    required this.name,
    required this.os,
    required this.consoleIds,
    this.exe,
    this.args = const ['{rom}'],
    this.package,
    this.activity,
    this.handoff = AndroidHandoff.documentLink,
    this.action,
    this.data,
    this.extras = const {},
    this.clearTask = false,
  });

  factory UserEmulator.fromJson(Map<String, dynamic> j) => UserEmulator(
        id: j['id'] as String,
        name: j['name'] as String? ?? 'Emulator',
        os: j['os'] == 'android' ? HostOs.android : HostOs.windows,
        consoleIds: (j['consoles'] as List? ?? const []).map((e) => '$e').toList(),
        exe: j['exe'] as String?,
        args: (j['args'] as List?)?.map((e) => '$e').toList() ?? const ['{rom}'],
        package: j['package'] as String?,
        activity: j['activity'] as String?,
        handoff: AndroidHandoff.byName(j['handoff'] as String?),
        action: j['action'] as String?,
        data: j['data'] as String?,
        extras: (j['extras'] as Map? ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        clearTask: j['clear_task'] == true,
      );

  /// "user:..." so it never collides with a catalog id.
  final String id;
  final String name;
  final HostOs os;
  final List<String> consoleIds;

  // Windows
  final String? exe;

  /// Command-line arguments; {rom} becomes the game file.
  final List<String> args;

  // Android
  final String? package;

  /// Optional activity class; without one Android picks the app's own.
  final String? activity;
  final AndroidHandoff handoff;
  final String? action;
  final String? data;
  final Map<String, String> extras;
  final bool clearTask;

  static String newId() => 'user:${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'os': os.name,
        'consoles': consoleIds,
        if (exe != null) 'exe': exe,
        'args': args,
        if (package != null) 'package': package,
        if (activity != null) 'activity': activity,
        'handoff': handoff.name,
        if (action != null) 'action': action,
        if (data != null) 'data': data,
        if (extras.isNotEmpty) 'extras': extras,
        if (clearTask) 'clear_task': true,
      };

  UserEmulator copyWith({List<String>? consoleIds}) => UserEmulator(
        id: id,
        name: name,
        os: os,
        consoleIds: consoleIds ?? this.consoleIds,
        exe: exe,
        args: args,
        package: package,
        activity: activity,
        handoff: handoff,
        action: action,
        data: data,
        extras: extras,
        clearTask: clearTask,
      );

  Emulator toEmulator() => Emulator(id, {
        'name': name,
        'user': true,
        'notes': os == HostOs.windows ? exe : package,
        os.name: {
          'source': {'type': 'user'},
        },
      });

  /// Null for "just open the app": the launcher opens [package] instead.
  LaunchSpec? get launchSpec {
    if (os == HostOs.windows) return LaunchSpec({'args': args.isEmpty ? ['{rom}'] : args});
    final pkg = package;
    if (pkg == null || handoff == AndroidHandoff.openOnly) return null;
    final act = activity?.trim() ?? '';
    return LaunchSpec({
      if (act.isNotEmpty) 'components': ['$pkg/$act'],
      if (act.isEmpty) 'packages': [pkg],
      'action': handoff == AndroidHandoff.custom ? action : handoff.action,
      'data': handoff == AndroidHandoff.custom ? data : handoff.data,
      if (handoff == AndroidHandoff.custom) 'extras': extras,
      'clear_task': clearTask,
    });
  }
}
