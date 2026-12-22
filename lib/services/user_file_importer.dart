import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/catalog.dart';
import 'file_validators.dart';
import 'settings.dart';

class ImportStep {
  ImportStep(this.emulatorName, this.message, {this.done = false});
  final String emulatorName;
  final String message;

  /// True when the file was copied into place; false for steps the user does.
  final bool done;
}

class ImportReport {
  ImportReport(this.validation, this.steps);
  final ValidationResult validation;
  final List<ImportStep> steps;
}

/// Puts a file the user dumped from their own console where each emulator
/// expects it. On Windows it copies into the emulators Console Cabinet
/// installed; on Android, emulators import keys through their own menus, so
/// it returns the steps instead.
class UserFileImporter {
  UserFileImporter(this.catalog, this.settings);
  final Catalog catalog;
  final Settings settings;

  Future<ImportReport> importFile(UserFile uf, String pickedPath) async {
    final validation = await FileValidators.validate(uf.validator, pickedPath);
    if (!validation.usable) return ImportReport(validation, const []);
    await settings.markPlaced(uf.id);

    final os = HostOs.current;
    final installed = settings.installed;
    final steps = <ImportStep>[];

    for (final entry in uf.targets.entries) {
      final emu = catalog.emulators[entry.key];
      if (emu == null || emu.buildFor(os) == null) continue;
      final t = entry.value;

      if (os == HostOs.android) {
        if (t.androidSteps != null) steps.add(ImportStep(emu.name, t.androidSteps!));
        continue;
      }

      final exe = installed[entry.key]?.exePath;
      if (t.windowsPath == null) continue;
      if (exe == null) {
        steps.add(ImportStep(emu.name, 'Not installed yet. Install it, then import this file again.'));
        continue;
      }
      final dest = await _copy(pickedPath, p.join(p.dirname(exe), t.windowsPath!), uf.pickFolder);
      steps.add(ImportStep(emu.name, 'Copied to $dest.${t.note != null ? ' ${t.note}' : ''}', done: true));
    }
    return ImportReport(validation, steps);
  }

  Future<String> _copy(String source, String target, bool isFolder) async {
    final intoFolder = target.endsWith('/') || isFolder;
    final destDir = intoFolder ? target : p.dirname(target);
    await Directory(destDir).create(recursive: true);

    if (isFolder) {
      // Firmware: copy every .nca flat into the target folder.
      await for (final e in Directory(source).list(recursive: true, followLinks: false)) {
        if (e is File && p.extension(e.path).toLowerCase() == '.nca') {
          await e.copy(p.join(destDir, p.basename(e.path)));
        }
      }
      return p.normalize(destDir);
    }
    final dest = intoFolder ? p.join(destDir, p.basename(source)) : target;
    await File(source).copy(dest);
    return p.normalize(dest);
  }
}
