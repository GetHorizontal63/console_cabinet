import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'archive_extractor.dart';
import 'downloader.dart';
import 'native_bridge.dart';
import 'settings.dart';

class UpdateInfo {
  UpdateInfo(this.version, this.notes, this.assetUrl, this.sizeBytes, this.pageUrl);
  final String version;
  final String notes;
  final String assetUrl;
  final int sizeBytes;
  final String pageUrl;
}

enum UpdatePhase { idle, checking, upToDate, available, downloading, ready, failed }

/// Checks this project's GitHub releases for a newer Console Cabinet, downloads
/// it and installs it: Android hands the APK to the system installer; Windows
/// swaps the app folder after the app exits and starts the new version.
/// Ported from romm_to_esde_downloader's Updater.kt.
class AppUpdater extends ChangeNotifier {
  AppUpdater(this.settings);

  static const owner = 'GetHorizontal63';
  static const repo = 'console_cabinet';
  static const latestApi = 'https://api.github.com/repos/$owner/$repo/releases/latest';
  static const releasesPage = 'https://github.com/$owner/$repo/releases';
  static const androidAsset = 'ConsoleCabinet-android.apk';
  static const windowsAsset = 'ConsoleCabinet-windows-x64.zip';
  static const windowsSetupAsset = 'ConsoleCabinet-windows-setup.exe';

  /// Windows: this copy was put in place by the installer (it has an
  /// uninstaller beside it), so updates run the next setup instead of
  /// swapping files in a portable folder.
  static bool get installedCopy =>
      Platform.isWindows && File(p.join(File(Platform.resolvedExecutable).parent.path, 'unins000.exe')).existsSync();

  final Settings settings;

  String currentVersion = '0';
  UpdatePhase phase = UpdatePhase.idle;
  UpdateInfo? info;
  double? fraction;
  String? message;
  File? file;

  /// True while the update dialog should be shown.
  bool prompt = false;
  bool _busy = false;

  /// How often a running app looks for a new release, and the shortest gap
  /// between two automatic checks (app resumes can come in quick bursts).
  static const watchEvery = Duration(hours: 6);
  static const minGap = Duration(minutes: 30);

  Timer? _timer;
  AppLifecycleListener? _life;
  DateTime? _lastCheck;

  /// The version an automatic check last prompted for: dismissing it means
  /// "not now", so later automatic checks this run don't prompt again.
  String? _promptedVersion;

  Future<void> init() async {
    try {
      currentVersion = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}
  }

  /// Checks now, then keeps watching while the app runs: every [watchEvery]
  /// and whenever the app returns to the foreground. Obeys the
  /// "Check for updates" setting each time, so turning it off stops prompts.
  void startWatching() {
    if (_timer != null) return;
    _timer = Timer.periodic(watchEvery, (_) => _autoCheck());
    _life = AppLifecycleListener(onResume: _autoCheck);
    _autoCheck();
  }

  void stopWatching() {
    _timer?.cancel();
    _timer = null;
    _life?.dispose();
    _life = null;
  }

  Future<void> _autoCheck() async {
    if (!settings.checkUpdates) return;
    // Never interrupt an open prompt, a download, or an update waiting to install.
    if (prompt || phase == UpdatePhase.downloading || phase == UpdatePhase.ready) return;
    final last = _lastCheck;
    if (last != null && DateTime.now().difference(last) < minGap) return;
    await check(manual: false);
  }

  @override
  void dispose() {
    stopWatching();
    super.dispose();
  }

  void _set(UpdatePhase ph, {String? msg}) {
    phase = ph;
    message = msg;
    notifyListeners();
  }

  /// Looks for a newer release. Automatic checks stay quiet on failure and
  /// respect a skipped version; manual checks always report back.
  Future<void> check({required bool manual}) async {
    if (_busy) return;
    _busy = true;
    _lastCheck = DateTime.now();
    _set(UpdatePhase.checking);
    try {
      final latest = await _fetchLatest();
      if (latest == null || !isNewer(latest.version, currentVersion)) {
        _set(UpdatePhase.upToDate);
      } else if (!manual && latest.version == settings.skippedUpdate) {
        _set(UpdatePhase.idle);
      } else {
        info = latest;
        // Profile still shows "View update" when an automatic check stays quiet.
        if (manual || latest.version != _promptedVersion) {
          _promptedVersion = latest.version;
          prompt = true;
        }
        _set(UpdatePhase.available);
      }
    } catch (e) {
      _set(manual ? UpdatePhase.failed : UpdatePhase.idle, msg: '$e');
    } finally {
      _busy = false;
    }
  }

  void dismiss() {
    prompt = false;
    notifyListeners();
  }

  void reopen() {
    if (phase == UpdatePhase.available || phase == UpdatePhase.ready) {
      prompt = true;
      notifyListeners();
    }
  }

  Future<void> skip() async {
    final v = info?.version;
    if (v != null) await settings.skipUpdate(v);
    dismiss();
  }

  Future<void> download() async {
    final u = info;
    if (u == null || _busy) return;
    _busy = true;
    prompt = true;
    fraction = null;
    _set(UpdatePhase.downloading);
    try {
      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'cc-update'));
      if (await dir.exists()) await dir.delete(recursive: true); // keep only the newest download
      await dir.create(recursive: true);
      final ext = p.extension(Uri.parse(u.assetUrl).path);
      final name = 'ConsoleCabinet-${u.version}${ext.isEmpty ? (Platform.isAndroid ? '.apk' : '.zip') : ext}';
      var last = DateTime.fromMillisecondsSinceEpoch(0);
      file = await Downloader().download(u.assetUrl, File(p.join(dir.path, name)), onProgress: (got, total) {
        final t = (total ?? 0) > 0 ? total! : u.sizeBytes;
        final now = DateTime.now();
        if (now.difference(last).inMilliseconds > 200) {
          last = now;
          fraction = t > 0 ? got / t : null;
          notifyListeners();
        }
      });
      _set(UpdatePhase.ready);
    } catch (e) {
      _set(UpdatePhase.failed, msg: 'Download failed: $e');
    } finally {
      _busy = false;
    }
  }

  /// Android asks once per app for permission to install other apps.
  Future<bool> canInstall() => Platform.isAndroid ? NativeBridge.canInstallPackages() : Future.value(true);

  Future<void> openInstallPermission() => NativeBridge.openInstallPermission();

  /// Android: opens the system installer. Windows: stages the new build,
  /// starts a helper that swaps it in once this process exits, then exits.
  Future<void> install() async {
    final f = file;
    if (f == null) return;
    if (Platform.isAndroid) {
      // Android refuses an update signed with a different key ("App not
      // installed" / "package conflicts"). Say so plainly, and keep the APK
      // where the user can install it after removing the old copy.
      if (await NativeBridge.apkMatchesSignature(f.path) == false) {
        final saved = await _keepInDownloads(f);
        _set(UpdatePhase.failed,
            msg: 'This update is signed with a different key than the Console Cabinet installed here, '
                "so Android can't install it over the top. This happens once, after the release key changed. "
                '${saved != null ? 'The update was saved to $saved. ' : ''}'
                'Uninstall Console Cabinet, then install the new APK; updates after that install in place.');
        return;
      }
      final r = await OpenFilex.open(f.path, type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done) _set(UpdatePhase.failed, msg: r.message);
      return;
    }
    if (Platform.isWindows) {
      try {
        if (f.path.toLowerCase().endsWith('.exe')) {
          await _runSetup(f);
        } else {
          await _installWindows(f);
        }
      } catch (e) {
        _set(UpdatePhase.failed, msg: 'Could not install: $e');
      }
    }
  }

  /// Copies the downloaded APK to the shared Download folder (it survives
  /// uninstalling the app). Returns where it went, or null.
  Future<String?> _keepInDownloads(File apk) async {
    try {
      final dir = Directory('/storage/emulated/0/Download');
      if (!await dir.exists()) return null;
      final dest = p.join(dir.path, p.basename(apk.path));
      await apk.copy(dest);
      return dest;
    } catch (_) {
      return null;
    }
  }

  /// Installed copy: the new setup replaces the files silently once this app
  /// has closed, keeps the shortcuts and uninstaller, and starts the new version.
  Future<void> _runSetup(File setup) async {
    await Process.start(
      setup.path,
      const ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-'],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }

  /// Portable copy (from the zip): unpack next to it and swap the files once
  /// this process exits.
  Future<void> _installWindows(File zip) async {
    final staging = Directory(p.join(zip.parent.path, 'staging'));
    if (await staging.exists()) await staging.delete(recursive: true);
    await ArchiveExtractor.extract(zip, staging, nested: false);
    // The release zip may wrap everything in one folder.
    var src = staging;
    final top = await staging.list().toList();
    if (top.length == 1 && top.single is Directory) src = top.single as Directory;
    final exe = Platform.resolvedExecutable;
    final appDir = File(exe).parent.path;
    if (!await File(p.join(src.path, p.basename(exe))).exists()) {
      throw StateError('The downloaded update does not contain ${p.basename(exe)}.');
    }
    String q(String s) => "'${s.replaceAll("'", "''")}'";
    final script = File(p.join(zip.parent.path, 'apply-update.ps1'));
    await script.writeAsString('''
\$ErrorActionPreference = 'Stop'
try { Wait-Process -Id $pid -Timeout 60 -ErrorAction SilentlyContinue } catch {}
Start-Sleep -Milliseconds 500
Copy-Item -Path (Join-Path ${q(src.path)} '*') -Destination ${q(appDir)} -Recurse -Force
Start-Process -FilePath ${q(exe)}
''');
    await Process.start(
      'powershell.exe',
      ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', script.path],
      mode: ProcessStartMode.detached,
    );
    exit(0);
  }

  Future<UpdateInfo?> _fetchLatest() async {
    final res = await http.get(Uri.parse(latestApi), headers: {
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'ConsoleCabinet-Updater',
    }).timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) return null; // no releases published yet
    if (res.statusCode != 200) throw HttpException('GitHub returned ${res.statusCode}');
    final o = jsonDecode(res.body);
    if (o is! Map) return null;
    final tag = o['tag_name'];
    if (tag is! String) return null;
    final want = Platform.isAndroid
        ? const [androidAsset]
        : installedCopy
            ? const [windowsSetupAsset, windowsAsset]
            : const [windowsAsset];
    final assets = (o['assets'] as List? ?? const []).whereType<Map>();
    Map? asset;
    for (final name in want) {
      asset ??= assets.where((a) => a['name'] == name).firstOrNull;
    }
    final url = asset?['browser_download_url'];
    if (url is! String) return null;
    return UpdateInfo(
      tag.replaceFirst(RegExp('^[vV]'), ''),
      (o['body'] as String? ?? '').trim(),
      url,
      (asset?['size'] as num?)?.toInt() ?? 0,
      o['html_url'] as String? ?? releasesPage,
    );
  }

  /// Compares dotted versions numerically: 1.10.0 > 1.9.2, and 1.2 == 1.2.0.
  static bool isNewer(String candidate, String current) {
    List<int> parts(String v) => v
        .split('-')
        .first
        .split('+')
        .first
        .split('.')
        .map((s) => int.tryParse(RegExp(r'^\d*').stringMatch(s) ?? '') ?? 0)
        .toList();
    final a = parts(candidate), b = parts(current);
    for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
      final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
