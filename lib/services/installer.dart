import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/catalog.dart';
import 'archive_extractor.dart';
import 'downloader.dart';
import 'esde.dart';
import 'settings.dart';
import 'source_resolver.dart';

typedef StatusCallback = void Function(String status, double? progress);

enum OutcomeKind {
  /// Windows: extracted and ready to launch.
  installed,

  /// Android: the system installer was shown.
  installerOpened,

  /// Android: APK downloaded; [InstallOutcome.path] can be handed to the installer.
  apkReady,

  /// A Play Store or web page was opened.
  opened,

  /// A Play Store or web page should be opened by the user ([InstallOutcome.url]).
  link,

  /// Windows firmware saved to [InstallOutcome.path].
  downloaded,
}

class InstallOutcome {
  InstallOutcome(this.kind, this.message, {this.path, this.url});
  final OutcomeKind kind;
  final String message;
  final String? path;
  final String? url;
}

/// Installs emulators and fetches official firmware on the current OS.
class Installer {
  Installer(this.settings, {SourceResolver? resolver, Downloader? downloader})
      : resolver = resolver ?? SourceResolver(),
        downloader = downloader ?? Downloader();

  final Settings settings;
  final SourceResolver resolver;
  final Downloader downloader;

  /// Installs [emu] for this OS. With [autoOpen] false (batch setup), nothing
  /// is opened on top of the app: APKs and store pages come back as outcomes
  /// the user opens one at a time.
  Future<InstallOutcome> installEmulator(Emulator emu,
      {StatusCallback? onStatus, bool autoOpen = true}) async {
    final os = HostOs.current;
    final build = emu.buildFor(os);
    if (build == null) throw StateError('${emu.name} has no ${os.label} build.');

    onStatus?.call('Looking up latest release…', null);
    final r = await resolver.resolve(build.source);

    if (r.kind != ResolvedKind.download) {
      final where = r.kind == ResolvedKind.store ? 'the Play Store' : 'your browser';
      if (!autoOpen) {
        return InstallOutcome(OutcomeKind.link, 'Install it from $where.', url: r.url);
      }
      await _openExternal(r.url);
      return InstallOutcome(OutcomeKind.opened, 'Opened in $where. Install it from there.', url: r.url);
    }

    final file = await _downloadTo(r, os, onStatus);
    if (os == HostOs.windows) return _installWindows(emu, build, file, r.version, onStatus);

    await settings.setInstalled(emu.id, InstalledRecord(version: r.version));
    if (!autoOpen) {
      return InstallOutcome(OutcomeKind.apkReady, 'Downloaded ${r.version}. Tap Install.', path: file.path);
    }
    return openApk(file.path);
  }

  Future<File> _downloadTo(ResolvedSource r, HostOs os, StatusCallback? onStatus) async {
    final base = os == HostOs.android
        ? (await getTemporaryDirectory()).path
        : p.join(settings.installRoot, '_downloads');
    final dest = File(p.join(base, r.fileName ?? 'download.bin'));
    await downloader.download(r.url, dest, onProgress: (got, total) {
      final mb = (got / 1048576).toStringAsFixed(1);
      onStatus?.call('Downloading… $mb MB', total == null || total == 0 ? null : got / total);
    });
    return dest;
  }

  /// Hands an APK to Android's package installer, which asks the user to confirm.
  Future<InstallOutcome> openApk(String path) async {
    final res = await OpenFilex.open(path, type: 'application/vnd.android.package-archive');
    if (res.type != ResultType.done) {
      throw StateError('Could not open the installer: ${res.message}. '
          'Allow Console Cabinet to install unknown apps in Android settings, then tap Install again.');
    }
    return InstallOutcome(OutcomeKind.installerOpened,
        'Android installer opened. Confirm the install there.', path: path);
  }

  Future<InstallOutcome> _installWindows(Emulator emu, PlatformBuild build, File archive,
      String version, StatusCallback? onStatus) async {
    // ES-DE's Emulators folder when ES-DE is installed, so both apps share one copy.
    final dir = Directory(EsDe.emulatorDir(emu.id) ?? p.join(settings.installRoot, emu.id));
    await dir.create(recursive: true);

    onStatus?.call('Extracting…', null);
    // Extracts over the existing folder, so settings and saves survive updates.
    await ArchiveExtractor.extract(archive, dir, nested: false);
    await archive.delete();

    final exe = await _findExe(dir, RegExp(build.exe ?? r'\.exe$', caseSensitive: false));
    if (exe == null) {
      throw StateError('Extracted ${emu.name}, but could not find its program file in ${dir.path}.');
    }
    final exeDir = p.dirname(exe);
    for (final f in build.portableFiles) {
      final marker = File(p.join(exeDir, f));
      if (!await marker.exists()) await marker.create();
    }
    for (final d in build.portableDirs) {
      await Directory(p.join(exeDir, d)).create(recursive: true);
    }

    await settings.setInstalled(emu.id, InstalledRecord(version: version, exePath: exe));
    await _createShortcut(emu.name, exe);
    return InstallOutcome(OutcomeKind.installed,
        'Installed ${version.isEmpty ? '' : '$version '}to $exeDir');
  }

  Future<String?> _findExe(Directory dir, RegExp pattern) async {
    String? best;
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is File && pattern.hasMatch(p.basename(e.path))) {
        // Prefer the shallowest match.
        if (best == null || p.split(e.path).length < p.split(best).length) best = e.path;
      }
    }
    return best;
  }

  Future<void> _createShortcut(String name, String exe) async {
    final appData = Platform.environment['APPDATA'];
    if (appData == null) return;
    final folder = p.join(appData, 'Microsoft', 'Windows', 'Start Menu', 'Programs', 'Console Cabinet');
    await Directory(folder).create(recursive: true);
    String q(String s) => "'${s.replaceAll("'", "''")}'";
    final lnk = p.join(folder, '$name.lnk');
    final script = r'$s=(New-Object -ComObject WScript.Shell).CreateShortcut(' '${q(lnk)});'
        ' \$s.TargetPath=${q(exe)}; \$s.WorkingDirectory=${q(p.dirname(exe))}; \$s.Save()';
    // A missing shortcut is not worth failing the install over.
    await Process.run('powershell', ['-NoProfile', '-NonInteractive', '-Command', script]);
  }

  /// Windows: start an installed emulator.
  Future<void> launch(String exePath) =>
      Process.start(exePath, const [], workingDirectory: p.dirname(exePath), mode: ProcessStartMode.detached);

  /// Official firmware: saved next to the emulators on Windows; on Android the
  /// browser downloads it to the Downloads folder, where emulators can pick it.
  Future<InstallOutcome> fetchFirmware(Firmware fw,
      {StatusCallback? onStatus, bool autoOpen = true}) async {
    if (HostOs.current == HostOs.android) {
      final how = fw.how[HostOs.android] ?? '';
      if (!autoOpen) {
        return InstallOutcome(OutcomeKind.link, 'Download it in your browser. $how', url: fw.url);
      }
      await _openExternal(fw.url);
      return InstallOutcome(OutcomeKind.opened, 'Downloading ${fw.fileName} in your browser. $how',
          url: fw.url);
    }
    final dest = File(p.join(settings.installRoot, 'firmware', fw.fileName));
    await downloader.download(fw.url, dest, onProgress: (got, total) {
      onStatus?.call('Downloading ${fw.fileName}…',
          total == null || total == 0 ? null : got / total);
    });
    await settings.markPlaced('fw:${fw.id}');
    return InstallOutcome(OutcomeKind.downloaded,
        'Saved to ${dest.path}. ${fw.how[HostOs.windows] ?? ''}', path: dest.path);
  }

  Future<void> _openExternal(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) throw StateError('Could not open $url');
  }

  Future<void> openPage(String url) => _openExternal(url);
}
