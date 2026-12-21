import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

class StorageAccess {
  /// Android: writing ES-DE style ROM folders on shared storage needs
  /// "All files access" on Android 11+, or the storage permission before that.
  /// Other platforms need nothing.
  static Future<bool> ensure() async {
    if (!Platform.isAndroid) return true;
    if (await Permission.manageExternalStorage.isGranted) return true;
    if ((await Permission.manageExternalStorage.request()).isGranted) return true;
    return (await Permission.storage.request()).isGranted;
  }
}
