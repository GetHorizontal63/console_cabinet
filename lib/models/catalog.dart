import 'dart:io' show Platform;

/// The two operating systems Console Cabinet supports.
enum HostOs {
  android,
  windows;

  /// The OS this build is running on. Other desktops (used only while
  /// developing) browse the Windows side of the catalog.
  static HostOs get current => Platform.isAndroid ? android : windows;

  String get label => this == android ? 'Android' : 'Windows';
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : const <String, dynamic>{};
List<String> _strings(Object? v) =>
    v is List ? v.map((e) => e.toString()).toList() : const <String>[];

/// Where a build comes from. See README "Catalog format" for the types.
class Source {
  Source(this.raw);
  final Map<String, dynamic> raw;

  String get type => raw['type'] as String? ?? '';
  String? get url => raw['url'] as String?;
  String? get repo => raw['repo'] as String?;
  String? get host => raw['host'] as String?;
  String? get tag => raw['tag'] as String?;
  String? get asset => raw['asset'] as String?;
  String? get package => raw['package'] as String?;
  String? get query => raw['query'] as String?;
  String? get sha256 => raw['sha256'] as String?;

  /// Sources the app downloads itself, as opposed to handing off to a store or browser.
  bool get isDownload =>
      const {'direct', 'github_release', 'forgejo_release', 'fdroid'}.contains(type);
}

class PlatformBuild {
  PlatformBuild(Map<String, dynamic> j)
      : source = Source(_map(j['source'])),
        exe = j['exe'] as String?,
        portableFiles = _strings(j['portable_files']),
        portableDirs = _strings(j['portable_dirs']),
        note = j['note'] as String?;

  final Source source;

  /// Windows only: regex for the main executable's file name inside the archive.
  final String? exe;

  /// Windows only: marker files/folders created next to the exe so the
  /// emulator keeps its data in its own folder (portable mode).
  final List<String> portableFiles;
  final List<String> portableDirs;
  final String? note;
}

class Emulator {
  Emulator(this.id, Map<String, dynamic> j)
      : name = j['name'] as String? ?? id,
        license = j['license'] as String? ?? '',
        homepage = j['homepage'] as String?,
        notes = j['notes'] as String?,
        experimental = j['experimental'] == true,
        builds = {
          for (final os in HostOs.values)
            if (j[os.name] is Map) os: PlatformBuild(_map(j[os.name])),
        };

  final String id;
  final String name;
  final String license;
  final String? homepage;
  final String? notes;
  final bool experimental;
  final Map<HostOs, PlatformBuild> builds;

  PlatformBuild? buildFor(HostOs os) => builds[os];
}

/// Official system software published by the console maker.
class Firmware {
  Firmware(this.id, Map<String, dynamic> j)
      : name = j['name'] as String? ?? id,
        vendor = j['vendor'] as String? ?? '',
        url = j['url'] as String? ?? '',
        page = j['page'] as String?,
        fileName = j['file'] as String? ?? 'firmware.bin',
        emulators = _strings(j['emulators']),
        how = {
          for (final os in HostOs.values)
            if (_map(j['how'])[os.name] is String) os: _map(j['how'])[os.name] as String,
        };

  final String id;
  final String name;
  final String vendor;
  final String url;
  final String? page;
  final String fileName;
  final List<String> emulators;
  final Map<HostOs, String> how;
}

class UserFileTarget {
  UserFileTarget(Map<String, dynamic> j)
      : windowsPath = j['windows'] as String?,
        androidSteps = j['android'] as String?,
        note = j['note'] as String?;

  /// Path relative to the emulator's exe folder. Ending in "/" means "into this folder".
  final String? windowsPath;
  final String? androidSteps;
  final String? note;
}

/// A file the user must dump from their own console (keys, BIOS, firmware).
/// The catalog never carries a download link for these.
class UserFile {
  UserFile(this.id, Map<String, dynamic> j)
      : name = j['name'] as String? ?? id,
        validator = j['validator'] as String? ?? '',
        pickFolder = j['pick'] == 'folder',
        required = j['required'] == true,
        description = j['description'] as String? ?? '',
        howToDump = j['how_to_dump'] as String? ?? '',
        targets = {
          for (final e in _map(j['targets']).entries)
            e.key: UserFileTarget(_map(e.value)),
        };

  final String id;
  final String name;
  final String validator;
  final bool pickFolder;
  final bool required;
  final String description;
  final String howToDump;
  final Map<String, UserFileTarget> targets;
}

/// How a console maps to a RomM platform and to a local ES-DE style folder.
class RommMapping {
  RommMapping(Map<String, dynamic> j)
      : folder = j['folder'] as String? ?? '',
        slugs = _strings(j['slugs']),
        unzip = j['unzip'] == true;

  /// Sub-folder under the ROMs root, following ES-DE's names (nes, psx, n3ds…).
  final String folder;

  /// RomM platform slugs or fs_slugs that belong to this console, in priority order.
  final List<String> slugs;

  /// Whether archives are extracted after download by default (disc systems).
  final bool unzip;
}

class Console {
  Console(Map<String, dynamic> j)
      : id = j['id'] as String,
        name = j['name'] as String? ?? '',
        shortName = (j['short'] as String?) ?? (j['name'] as String? ?? ''),
        maker = j['maker'] as String? ?? '',
        emulatorIds = _strings(j['emulators']),
        firmwareIds = _strings(j['firmware']),
        userFileIds = _strings(j['user_files']),
        romm = j['romm'] is Map ? RommMapping(_map(j['romm'])) : null;

  final String id;
  final String name;

  /// Compact label for tags and tiles ("PS2"); falls back to [name].
  final String shortName;
  final String maker;
  final List<String> emulatorIds;
  final List<String> firmwareIds;
  final List<String> userFileIds;
  final RommMapping? romm;
}

class Catalog {
  Catalog.fromJson(Map<String, dynamic> j)
      : schema = j['schema'] as int? ?? 0,
        updated = j['updated'] as String? ?? '',
        consoles = (j['consoles'] as List? ?? const [])
            .map((c) => Console(_map(c)))
            .toList(),
        emulators = {
          for (final e in _map(j['emulators']).entries) e.key: Emulator(e.key, _map(e.value)),
        },
        firmware = {
          for (final e in _map(j['firmware']).entries) e.key: Firmware(e.key, _map(e.value)),
        },
        userFiles = {
          for (final e in _map(j['user_files']).entries) e.key: UserFile(e.key, _map(e.value)),
        };

  static const supportedSchema = 1;

  final int schema;
  final String updated;
  final List<Console> consoles;
  final Map<String, Emulator> emulators;
  final Map<String, Firmware> firmware;
  final Map<String, UserFile> userFiles;

  /// Emulators for [console] that have a build for [os], in catalog order.
  List<Emulator> emulatorsFor(Console console, HostOs os) => [
        for (final id in console.emulatorIds)
          if (emulators[id]?.buildFor(os) != null) emulators[id]!,
      ];

  List<Firmware> firmwareFor(Console console) =>
      [for (final id in console.firmwareIds) if (firmware[id] != null) firmware[id]!];

  List<UserFile> userFilesFor(Console console) =>
      [for (final id in console.userFileIds) if (userFiles[id] != null) userFiles[id]!];
}
