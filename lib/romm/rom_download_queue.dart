import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../services/archive_extractor.dart';
import '../services/native_bridge.dart';
import 'romm_client.dart';
import 'romm_models.dart';
import 'romm_session.dart';
import 'romm_store.dart';

enum JobState { queued, running, done, failed, cancelled }

class RomJob {
  RomJob(this.rom, this.consoleId);
  final Rom rom;
  final String consoleId;
  JobState state = JobState.queued;
  String phase = 'Waiting';
  int done = 0;
  int total = 0;
  String? error;
  bool _cancel = false;

  double? get progress => total > 0 ? (done / total).clamp(0.0, 1.0).toDouble() : null;
  bool get active => state == JobState.queued || state == JobState.running;
}

class _Cancelled implements Exception {}

/// Downloads ROMs from the user's RomM server into ES-DE style console
/// folders, two at a time. On Android a foreground service keeps downloads
/// going in the background with a progress notification.
/// Ported from romm_to_esde_downloader's DownloadQueue and DownloadWorker.
class RomDownloadQueue extends ChangeNotifier {
  RomDownloadQueue(this.session) {
    NativeBridge.onCancelAll = cancelAll;
  }

  final RommSession session;
  RommStore get store => session.store;

  final jobs = <RomJob>[];
  int _running = 0;

  /// Two transfers at a time keeps NAS throughput high without thrashing SD cards.
  static const _parallel = 2;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastNative = DateTime.fromMillisecondsSinceEpoch(0);

  List<RomJob> get active => jobs.where((j) => j.active).toList();
  int get activeCount => jobs.where((j) => j.active).length;

  /// The active download for [romId], if any.
  RomJob? activeFor(int romId) => jobs.where((j) => j.rom.id == romId && j.active).firstOrNull;
  RomJob? latestFor(int romId) => jobs.where((j) => j.rom.id == romId).lastOrNull;

  void enqueue(Rom rom, String consoleId) {
    if (activeFor(rom.id) != null) return;
    jobs.add(RomJob(rom, consoleId));
    notifyListeners();
    _pump();
  }

  void cancel(int romId) {
    for (final j in jobs.where((j) => j.rom.id == romId && j.active)) {
      j._cancel = true;
      if (j.state == JobState.queued) {
        j
          ..state = JobState.cancelled
          ..phase = 'Cancelled';
      }
    }
    _afterChange();
  }

  void cancelAll() {
    for (final j in active) {
      cancel(j.rom.id);
    }
  }

  void clearFinished() {
    jobs.removeWhere((j) => !j.active);
    notifyListeners();
  }

  /// Deletes the files this app wrote for a ROM.
  Future<bool> deleteLocal(int romId) async {
    final e = store.installedFor(romId);
    if (e == null) return false;
    var ok = true;
    for (final n in e.names) {
      final path = p.join(e.dir, n);
      try {
        final type = await FileSystemEntity.type(path);
        if (type == FileSystemEntityType.directory) {
          await Directory(path).delete(recursive: true);
        } else if (type != FileSystemEntityType.notFound) {
          await File(path).delete();
        }
      } catch (_) {
        ok = false;
      }
    }
    if (ok) await store.removeInstalled(romId);
    await session.rescan();
    return ok;
  }

  void _pump() {
    while (_running < _parallel) {
      final next = jobs.where((j) => j.state == JobState.queued).firstOrNull;
      if (next == null) break;
      _running++;
      next
        ..state = JobState.running
        ..phase = 'Starting';
      unawaited(_run(next).whenComplete(() {
        _running--;
        _afterChange(force: true);
        _pump();
      }));
    }
    _afterChange(force: true);
  }

  void _afterChange({bool force = false}) {
    notifyListeners();
    _updateNative(force: force);
  }

  /// Keeps the Android notification in step: a summary while anything is active, gone when idle.
  void _updateNative({bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(_lastNative).inMilliseconds < 1000) return;
    _lastNative = now;
    final act = active;
    if (act.isEmpty) {
      NativeBridge.stopProgress();
      return;
    }
    final running = act.where((j) => j.state == JobState.running).toList();
    final total = running.fold<int>(0, (a, j) => a + j.total);
    final done = running.fold<int>(0, (a, j) => a + j.done);
    final title = act.length == 1 ? act.first.rom.name : 'Downloading ${act.length} games';
    final text = running.isEmpty
        ? 'Waiting'
        : running.length == 1
            ? '${running.first.phase}${total > 0 ? ' · ${formatBytes(done)} / ${formatBytes(total)}' : ''}'
            : '${running.length} active${total > 0 ? ' · ${formatBytes(done)} / ${formatBytes(total)}' : ''}';
    NativeBridge.showProgress(title, text, total > 0 ? (done * 100 ~/ total) : -1);
  }

  void _report(RomJob j, String phase, int done, int total) {
    j
      ..phase = phase
      ..done = done
      ..total = total;
    final now = DateTime.now();
    if (now.difference(_lastNotify).inMilliseconds >= 250 || (total > 0 && done >= total)) {
      _lastNotify = now;
      notifyListeners();
    }
    _updateNative();
  }

  Future<void> _run(RomJob j) async {
    try {
      final api = session.client;
      if (api == null) throw StateError('Not connected to a RomM server.');
      final console = session.consoleById(j.consoleId);
      if (console == null) throw StateError('Unknown console ${j.consoleId}');
      final cfg = store.console(console.id);
      final unzip = session.unzipFor(console);
      final dir = Directory(session.folderFor(console));
      await dir.create(recursive: true);

      _report(j, 'Fetching details', 0, 0);
      final rom = await api.rom(j.rom.id);
      final total = rom.sizeBytes > 0 ? rom.sizeBytes : rom.files.fold<int>(0, (a, f) => a + f.size);

      var fileName = _safe(rom.multiFile ? '${rom.fsName}.zip' : rom.fsName);
      try {
        await _fetch(j, dir, fileName, 0, total, () => api.openContent(rom));
      } on RommException catch (e) {
        // RomM's ROM route 404s when its "file on disk" flag is stale (e.g. "ROM 12 has no
        // file to download") even though the files exist. Fall back to fetching each file by id.
        if (e.code != 404 || rom.files.isEmpty) rethrow;
        if (rom.files.length == 1) {
          fileName = _safe(rom.files.single.name);
          await _fetch(j, dir, fileName, 0, total, () => api.openFileContent(rom.files.single));
        } else {
          await _fetchEachFile(j, api, rom, dir, total, unzip, cfg);
          await store.putInstalled(rom.id, InstalledEntry(console.id, dir.path, [_safe(rom.fsName)]));
          await _finish(j);
          return;
        }
      }

      var names = [fileName];
      if (unzip && ArchiveExtractor.isArchive(fileName)) {
        _report(j, 'Extracting', 0, 0);
        names = await _extractIntoPlace(File(p.join(dir.path, fileName)), dir, rom, cfg);
      }
      await store.putInstalled(rom.id, InstalledEntry(console.id, dir.path, names.toSet().toList()));
      await _finish(j);
    } on _Cancelled {
      j
        ..state = JobState.cancelled
        ..phase = 'Cancelled';
    } catch (e) {
      j
        ..state = JobState.failed
        ..error = e.toString().replaceFirst('Bad state: ', '')
        ..phase = 'Failed';
      NativeBridge.notify(_notifyId(j), 'Download failed', '${j.rom.name}: ${j.error}');
    }
  }

  int _notifyId(RomJob j) => 500000 + j.rom.id;

  Future<void> _finish(RomJob j) async {
    j
      ..state = JobState.done
      ..phase = 'Done';
    await session.rescan();
    NativeBridge.notify(_notifyId(j), 'Downloaded', '${j.rom.name} is ready');
  }

  /// The game came as a folder of files: fetch each one into place.
  Future<void> _fetchEachFile(
      RomJob j, RommClient api, Rom rom, Directory dir, int total, bool unzip, ConsoleConfig cfg) async {
    final root = Directory(p.join(dir.path, _safe(rom.fsName)));
    var done = 0;
    final archives = <File>[];
    for (final f in rom.files) {
      final segs = f.relPath.split('/').where((s) => s.isNotEmpty && s != '.' && s != '..').map(_safe).toList();
      final name = segs.isEmpty ? _safe(f.name) : segs.last;
      final sub = Directory(p.joinAll([root.path, ...segs.take(segs.isEmpty ? 0 : segs.length - 1)]));
      await sub.create(recursive: true);
      done += await _fetch(j, sub, name, done, total, () => api.openFileContent(f));
      if (ArchiveExtractor.isArchive(name)) archives.add(File(p.join(sub.path, name)));
    }
    // Any of them that are archives get extracted in place.
    if (unzip) {
      for (final a in archives) {
        _report(j, 'Extracting', 0, 0);
        await ArchiveExtractor.extract(a, a.parent);
        if (cfg.deleteArchiveAfterExtract) await a.delete();
      }
    }
  }

  /// Extracts next to the archive. Games made of several files always get
  /// their own folder; single files follow the "folder per game" setting.
  /// Returns the top-level names created in the console folder.
  Future<List<String>> _extractIntoPlace(File archive, Directory dir, Rom rom, ConsoleConfig cfg) async {
    final tmp = Directory(p.join(dir.path, '.cc-extract-${rom.id}'));
    if (await tmp.exists()) await tmp.delete(recursive: true);
    try {
      await ArchiveExtractor.extract(archive, tmp);
      final files = await tmp.list(recursive: true, followLinks: false).where((e) => e is File).toList();
      final gameFolder = rom.multiFile
          ? rom.fsName
          : (cfg.extractIntoGameFolder || files.length > 1)
              ? (rom.fsNameNoExt.isEmpty ? rom.fsName : rom.fsNameNoExt)
              : null;

      final archiveName = p.basename(archive.path);
      final keepArchive = !cfg.deleteArchiveAfterExtract;
      final created = <String>[];
      if (gameFolder != null) {
        final name = _safe(gameFolder);
        final target = Directory(p.join(dir.path, name));
        if (!keepArchive) await archive.delete();
        if (await target.exists()) await target.delete(recursive: true);
        await tmp.rename(target.path);
        created.add(name);
      } else {
        // Everything at the top of the archive moves into the console folder.
        await for (final e in tmp.list(followLinks: false)) {
          final name = p.basename(e.path);
          final dest = p.join(dir.path, name);
          final existing = await FileSystemEntity.type(dest);
          if (existing == FileSystemEntityType.directory) {
            await Directory(dest).delete(recursive: true);
          } else if (existing != FileSystemEntityType.notFound) {
            await File(dest).delete();
          }
          await e.rename(dest);
          created.add(name);
        }
        await tmp.delete(recursive: true);
        if (!keepArchive && await archive.exists()) await archive.delete();
      }
      if (keepArchive) created.add(archiveName);
      return created;
    } finally {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    }
  }

  /// Streams a response into [dir]/[name] via a .part file. Returns bytes written.
  Future<int> _fetch(RomJob j, Directory dir, String name, int offset, int total,
      Future<http.StreamedResponse> Function() open) async {
    final part = File(p.join(dir.path, '$name.part'));
    final res = await open();
    final t = total > 0 ? total : (res.contentLength ?? 0);
    final sink = part.openWrite();
    var done = 0;
    try {
      await for (final chunk in res.stream) {
        if (j._cancel) throw _Cancelled();
        sink.add(chunk);
        done += chunk.length;
        _report(j, 'Downloading', offset + done, t);
      }
      await sink.close();
    } catch (_) {
      await sink.close();
      if (await part.exists()) await part.delete();
      rethrow;
    }
    final dest = File(p.join(dir.path, name));
    if (await dest.exists()) await dest.delete();
    await part.rename(dest.path);
    return done;
  }

  /// Strips characters Windows and Android storage refuse in file names.
  static String _safe(String name) => name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
}
