import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

enum Verdict { ok, warning, invalid }

class ValidationResult {
  const ValidationResult(this.verdict, this.message);
  final Verdict verdict;
  final String message;
  bool get usable => verdict != Verdict.invalid;
}

/// Sanity checks on files the user dumped from their own console. They check
/// shape (size, text format), not authenticity: nothing here carries or
/// compares against copyrighted data.
class FileValidators {
  static Future<ValidationResult> validate(String validator, String path) async {
    try {
      switch (validator) {
        case 'switch_prod_keys':
          return await _keyFile(path,
              line: RegExp(r'^[a-z0-9_]+\s*=\s*[0-9a-fA-F]+$'),
              mustContain: 'header_key',
              label: 'prod.keys');
        case 'switch_title_keys':
          return await _keyFile(path,
              line: RegExp(r'^[0-9a-fA-F]{32}\s*=\s*[0-9a-fA-F]{32}$'), label: 'title.keys');
        case 'citra_aes_keys':
          return await _keyFile(path,
              line: RegExp(r'^(slot0x|generator|common|dlp|nfc)\w*\s*=\s*[0-9a-fA-F]+$', caseSensitive: false),
              label: 'aes_keys.txt');
        case 'cemu_keys':
          return await _keyFile(path,
              line: RegExp(r'^[0-9a-fA-F]{32}\b'), label: 'keys.txt', allowComments: true);
        case 'ps1_bios':
          return await _size(path, {512 * 1024}, 'PS1 BIOS (512 KB)');
        case 'ps2_bios':
          return await _size(path, {4 * 1024 * 1024}, 'PS2 BIOS (4 MB)', warnOnly: true);
        case 'xbox_bios':
          return await _size(path, {256 * 1024, 1024 * 1024}, 'Xbox flash ROM (256 KB or 1 MB)');
        case 'xbox_mcpx':
          return await _size(path, {512}, 'MCPX boot ROM (512 bytes)');
        case 'switch_firmware_dir':
          return await _ncaFolder(path);
        default:
          return const ValidationResult(Verdict.warning, 'No check available for this file.');
      }
    } on FileSystemException catch (e) {
      return ValidationResult(Verdict.invalid, 'Could not read the file: ${e.message}');
    }
  }

  static Future<ValidationResult> _keyFile(String path,
      {required RegExp line, required String label, String? mustContain, bool allowComments = false}) async {
    final f = File(path);
    if (await f.length() > 1024 * 1024) {
      return ValidationResult(Verdict.invalid, 'Too large to be a $label file.');
    }
    final String text;
    try {
      text = await f.readAsString(encoding: utf8);
    } on FormatException {
      return ValidationResult(Verdict.invalid, 'Not a text file, so not a valid $label.');
    }
    final lines = const LineSplitter()
        .convert(text)
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !(allowComments && (l.startsWith('#') || l.startsWith(';'))))
        .toList();
    if (lines.isEmpty) return ValidationResult(Verdict.invalid, '$label is empty.');
    final good = lines.where(line.hasMatch).length;
    if (good == 0) {
      return ValidationResult(Verdict.invalid, 'This does not look like a $label file.');
    }
    if (mustContain != null && !text.contains(mustContain)) {
      return ValidationResult(Verdict.warning, '$label is missing "$mustContain". It may be incomplete.');
    }
    if (good < lines.length) {
      return ValidationResult(Verdict.warning,
          '$label: ${lines.length - good} of ${lines.length} lines are not in the expected format.');
    }
    return ValidationResult(Verdict.ok, '$label looks valid ($good entries).');
  }

  static Future<ValidationResult> _size(String path, Set<int> sizes, String label,
      {bool warnOnly = false}) async {
    final len = await File(path).length();
    if (sizes.contains(len)) return ValidationResult(Verdict.ok, 'Size matches a $label.');
    return ValidationResult(warnOnly ? Verdict.warning : Verdict.invalid,
        'Unexpected size ($len bytes) for a $label.');
  }

  static Future<ValidationResult> _ncaFolder(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      return const ValidationResult(Verdict.invalid, 'That folder does not exist.');
    }
    var nca = 0;
    await for (final e in dir.list(recursive: true, followLinks: false)) {
      if (e is File && p.extension(e.path).toLowerCase() == '.nca') nca++;
    }
    if (nca == 0) return const ValidationResult(Verdict.invalid, 'No .nca files in this folder.');
    if (nca < 50) {
      return ValidationResult(Verdict.warning, 'Only $nca .nca files. A full firmware usually has 200 or more.');
    }
    return ValidationResult(Verdict.ok, 'Found $nca firmware files.');
  }
}
