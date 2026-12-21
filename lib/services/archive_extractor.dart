import 'dart:io';

import 'package:path/path.dart' as p;

import 'native_bridge.dart';

class ArchiveExtractor {
  /// How many archives-inside-archives deep [extract] will go; stops runaway nesting.
  static const maxNestedDepth = 4;

  static bool isArchive(String name) {
    final n = name.toLowerCase();
    return n.endsWith('.zip') || n.endsWith('.7z');
  }

  /// Extracts a .zip or .7z into [dest]. Archives found inside are extracted
  /// in place too (recursively) and then deleted, as in romm_to_esde_downloader.
  /// Android uses Apache Commons Compress; Windows uses its built-in tar
  /// (libarchive) and falls back to 7-Zip.
  static Future<void> extract(File archive, Directory dest, {bool nested = true}) async {
    await dest.create(recursive: true);
    await _extractOne(archive, dest);
    if (nested) await _extractNested(dest, 1);
  }

  static Future<void> _extractNested(Directory dir, int depth) async {
    if (depth > maxNestedDepth) return;
    final inner = await dir
        .list(recursive: true, followLinks: false)
        .where((e) => e is File && isArchive(e.path))
        .cast<File>()
        .toList();
    for (final a in inner) {
      await _extractOne(a, a.parent);
      await a.delete();
    }
    if (inner.isNotEmpty) await _extractNested(dir, depth + 1);
  }

  static Future<void> _extractOne(File archive, Directory dest) async {
    if (Platform.isAndroid) return NativeBridge.extract(archive.path, dest.path);
    if (Platform.isWindows) return _extractWindows(archive, dest);
    final res = await Process.run('tar', ['-xf', archive.path, '-C', dest.path]);
    if (res.exitCode != 0) throw StateError('Could not extract ${p.basename(archive.path)}: ${res.stderr}');
  }

  static Future<void> _extractWindows(File archive, Directory dest) async {
    final tar = p.join(Platform.environment['SystemRoot'] ?? r'C:\Windows', 'System32', 'tar.exe');
    final res = await Process.run(tar, ['-xf', archive.path, '-C', dest.path]);
    if (res.exitCode == 0) return;
    for (final env in ['ProgramFiles', 'ProgramFiles(x86)']) {
      final root = Platform.environment[env];
      if (root == null) continue;
      final sevenZip = p.join(root, '7-Zip', '7z.exe');
      if (await File(sevenZip).exists()) {
        final r2 = await Process.run(sevenZip, ['x', '-y', '-o${dest.path}', archive.path]);
        if (r2.exitCode == 0) return;
      }
    }
    throw StateError('Could not extract ${p.basename(archive.path)}. '
        'If it is a .7z file, install 7-Zip and try again.\n${res.stderr}');
  }
}
