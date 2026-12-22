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

  /// Called when a display is added or removed (two-screen devices, or an
  /// external monitor plugged in).
  static void Function()? onDisplaysChanged;

  static void init() {
    if (!available) return;
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'cancelAll':
          onCancelAll?.call();
        case 'displaysChanged':
          onDisplaysChanged?.call();
      }
      return null;
    });
  }

  /// Starts [rom] in an Android emulator using its launch recipe. Returns the
  /// package started; throws PlatformException('notInstalled') when none of
  /// the recipe's activities is installed.
  ///
  /// [releaseSecondScreen]: close the companion screen first so the emulator
  /// can use the second display (two-screen consoles). Otherwise the
  /// companion shows [title] as now playing.
  static Future<String?> launchGame(Map<String, Object?> spec, String rom,
          {String? core, bool releaseSecondScreen = false, String? title, String? console}) =>
      _ch.invokeMethod<String>('launchGame', {
        'spec': spec,
        'rom': rom,
        'core': core,
        'releaseSecondScreen': releaseSecondScreen,
        'title': title,
        'console': console,
      });

  /// Opens the first installed app of [packages]; false when none is installed.
  static Future<bool> openApp(List<String> packages, {bool releaseSecondScreen = false}) async =>
      await _ch.invokeMethod<bool>('openApp', {'packages': packages, 'releaseSecondScreen': releaseSecondScreen}) ??
      false;

  /// Installed apps that can be opened, for adding one as an emulator.
  static Future<List<InstalledApp>> installedApps() async {
    if (!available) return const [];
    final list = await _ch.invokeListMethod<Map>('installedApps') ?? const [];
    final apps = [
      for (final m in list) InstalledApp('${m['package']}', '${m['label']}'),
    ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return apps;
  }

  /// The displays Android reports, the built-in one first.
  static Future<List<DisplayInfo>> displays() async {
    if (!available) return const [];
    try {
      final list = await _ch.invokeListMethod<Map>('displays') ?? const [];
      return [for (final m in list) DisplayInfo.fromMap(m)];
    } on PlatformException catch (_) {
      return const [];
    }
  }

  /// Shows (or updates) Console Cabinet's companion screen on the second
  /// display with [state] (see lib/companion.dart). Returns false when there
  /// is no second display.
  static Future<bool> showCompanion(Map<String, Object?> state) async {
    if (!available) return false;
    try {
      return await _ch.invokeMethod<bool>('showCompanion', {'state': state}) ?? false;
    } on PlatformException catch (_) {
      return false;
    }
  }

  static Future<void> hideCompanion() async {
    if (!available) return;
    try {
      await _ch.invokeMethod<void>('hideCompanion');
    } on PlatformException catch (_) {}
  }

  /// Whether the APK at [path] is signed with the same key as this app.
  /// Android refuses to install an update signed with a different key; null
  /// when it can't be told.
  static Future<bool?> apkMatchesSignature(String path) async {
    if (!available) return null;
    try {
      return await _ch.invokeMethod<bool>('apkMatchesSignature', {'path': path});
    } on PlatformException catch (_) {
      return null;
    }
  }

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

class InstalledApp {
  const InstalledApp(this.package, this.label);
  final String package;
  final String label;
}

class DisplayInfo {
  const DisplayInfo({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.builtIn,
    required this.isDefault,
    required this.secondary,
  });

  factory DisplayInfo.fromMap(Map m) => DisplayInfo(
        id: (m['id'] as num?)?.toInt() ?? 0,
        name: '${m['name'] ?? ''}',
        width: (m['width'] as num?)?.toInt() ?? 0,
        height: (m['height'] as num?)?.toInt() ?? 0,
        builtIn: m['builtIn'] == true,
        isDefault: m['default'] == true,
        secondary: m['secondary'] == true,
      );

  final int id;
  final String name;
  final int width;
  final int height;

  /// Part of the device (a two-screen handheld's second screen), not a
  /// monitor or TV plugged in or cast to.
  final bool builtIn;
  final bool isDefault;

  /// The display Console Cabinet uses as the second screen.
  final bool secondary;
}
