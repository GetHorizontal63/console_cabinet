import 'dart:io';

import 'package:flutter/services.dart';

/// Android-only native helpers (see platform/android/kotlin): archive
/// extraction with Apache Commons Compress, a foreground service that keeps
/// downloads running in the background, and notifications. Every call is a
/// no-op on other platforms.
class NativeBridge {
  static const _ch = MethodChannel('console_cabinet/native');
  static bool get available => Platform.isAndroid;

  /// Called when the user taps "Cancel all" on the download notification.
  static void Function()? onCancelAll;

  static void init() {
    if (!available) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'cancelAll') onCancelAll?.call();
      return null;
    });
  }

  /// Starts [rom] in an Android emulator using its catalog launch recipe.
  /// Returns the package started; throws PlatformException('notInstalled')
  /// when none of the recipe's activities is installed.
  static Future<String?> launchGame(Map<String, Object?> spec, String rom, {String? core}) =>
      _ch.invokeMethod<String>('launchGame', {'spec': spec, 'rom': rom, 'core': core});

  /// Opens the first installed app of [packages]; false when none is installed.
  static Future<bool> openApp(List<String> packages) async =>
      await _ch.invokeMethod<bool>('openApp', {'packages': packages}) ?? false;

  /// Extracts a .zip or .7z into [dest]; entries escaping [dest] are skipped.
  static Future<void> extract(String archive, String dest) =>
      _ch.invokeMethod<void>('extract', {'archive': archive, 'dest': dest});

  /// Shows or updates the ongoing download notification and keeps the app
  /// alive in the background. [percent] < 0 shows an indeterminate bar.
  static Future<void> showProgress(String title, String text, int percent) async {
    if (!available) return;
    try {
      await _ch.invokeMethod<void>('progress', {'title': title, 'text': text, 'percent': percent});
    } on PlatformException catch (_) {}
  }

  static Future<void> stopProgress() async {
    if (!available) return;
    try {
      await _ch.invokeMethod<void>('stop');
    } on PlatformException catch (_) {}
  }

  /// A one-off notification, for a finished or failed download.
  static Future<void> notify(int id, String title, String text) async {
    if (!available) return;
    try {
      await _ch.invokeMethod<void>('notify', {'id': id, 'title': title, 'text': text});
    } on PlatformException catch (_) {}
  }

  static Future<bool> canInstallPackages() async {
    if (!available) return true;
    return await _ch.invokeMethod<bool>('canInstallPackages') ?? false;
  }

  /// Opens Android's "Install unknown apps" setting for this app.
  static Future<void> openInstallPermission() async {
    if (available) await _ch.invokeMethod<void>('openInstallPermission');
  }
}
