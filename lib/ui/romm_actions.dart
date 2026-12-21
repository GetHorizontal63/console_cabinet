import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/catalog.dart';
import '../romm/game_keys.dart';
import '../romm/romm_models.dart';
import '../screens/romm/console_games_screen.dart';
import '../screens/romm/console_settings_screen.dart';
import '../screens/romm/game_screen.dart';
import '../screens/romm/search_screen.dart';
import '../services/storage_access.dart';
import 'romm_widgets.dart';

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Opens a game; a group with several versions passes them all so the user can choose.
void openGame(BuildContext context, GameGroup g) =>
    push(context, GameScreen(romId: g.primary.id, versionIds: g.versions.length > 1 ? g.ids : const []));

void openGameById(BuildContext context, int romId) => push(context, GameScreen(romId: romId));

void openConsole(BuildContext context, Console c) => push(context, ConsoleGamesScreen(consoleId: c.id));

void openConsoleSettings(BuildContext context, Console c) => push(context, ConsoleSettingsScreen(consoleId: c.id));

void openSearch(BuildContext context) => push(context, const SearchScreen());

bool _askedNotifications = false;

/// Android needs "All files access" to write ES-DE folders, and (13+) permission
/// to show download notifications. Returns false when storage was refused.
Future<bool> ensureDownloadPermissions(BuildContext context) async {
  if (!Platform.isAndroid) return true;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (!await StorageAccess.ensure()) {
    messenger?.showSnackBar(const SnackBar(
      content: Text('Console Cabinet needs "All files access" to save games into your ROMs folder.'),
    ));
    return false;
  }
  if (!_askedNotifications) {
    _askedNotifications = true;
    await Permission.notification.request();
  }
  return true;
}

Future<void> downloadRom(BuildContext context, Rom rom, String consoleId) async {
  final q = context.downloads;
  if (!await ensureDownloadPermissions(context)) return;
  q.enqueue(rom, consoleId);
}

Future<void> downloadMany(BuildContext context, List<Rom> roms, String consoleId) async {
  final q = context.downloads;
  if (!await ensureDownloadPermissions(context)) return;
  for (final r in roms) {
    q.enqueue(r, consoleId);
  }
}

void showError(BuildContext context, Object e) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
