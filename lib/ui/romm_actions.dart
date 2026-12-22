import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/catalog.dart';
import '../romm/game_keys.dart';
import '../romm/romm_models.dart';
import '../screens/romm/console_games_screen.dart';
import '../screens/romm/console_settings_screen.dart';
import '../screens/romm/game_screen.dart';
import '../screens/play_screen.dart';
import '../screens/romm/search_screen.dart';
import '../services/game_launcher.dart';
import '../services/storage_access.dart';
import 'cc_widgets.dart';
import 'romm_widgets.dart';
import 'theme.dart';

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Opens a game; a group with several versions passes them all so the user can choose.
void openGame(BuildContext context, GameGroup g) =>
    push(context, GameScreen(romId: g.primary.id, versionIds: g.versions.length > 1 ? g.ids : const []));

void openGameById(BuildContext context, int romId) => push(context, GameScreen(romId: romId));

void openConsole(BuildContext context, Console c) => push(context, ConsoleGamesScreen(consoleId: c.id));

void openConsoleSettings(BuildContext context, Console c) => push(context, ConsoleSettingsScreen(consoleId: c.id));

void openSearch(BuildContext context, [String initial = '']) => push(context, SearchScreen(initial: initial));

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

/// Click-to-play for a group: plays the first version on this device, or
/// opens the game page when none is downloaded yet.
Future<void> playGroup(BuildContext context, GameGroup g, String? consoleId) async {
  final s = context.romm;
  final c = consoleId != null ? s.consoleById(consoleId) : s.consoleForPlatform(g.primary.platformId);
  if (c == null) {
    openGame(context, g);
    return;
  }
  final launcher = GameLauncher(context.services);
  Rom? pick;
  for (final r in g.versions) {
    if (await launcher.romPath(r, c) != null) {
      pick = r;
      break;
    }
  }
  if (!context.mounted) return;
  if (pick == null) {
    openGame(context, g);
    return;
  }
  await playGame(context, pick, c);
}

/// Starts [rom] with its console's emulator, like ES-DE: no setup screens.
/// Windows opens the play screen with the emulator docked inside it.
Future<void> playGame(BuildContext context, Rom rom, Console c) async {
  final services = context.services;
  if (Platform.isAndroid && !await StorageAccess.ensure()) {
    if (context.mounted) showError(context, 'Console Cabinet needs "All files access" to hand games to emulators.');
    return;
  }
  if (!context.mounted) return;
  final nav = Navigator.of(context, rootNavigator: true);
  final status = ValueNotifier<(String, double?)>(('Preparing…', null));
  var showing = true;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: ValueListenableBuilder<(String, double?)>(
        valueListenable: status,
        builder: (context, v, _) => CcDialog(
          kicker: 'Starting',
          title: rom.name,
          body: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(v.$1, style: CcType.body(13, color: Cc.dim)),
            const SizedBox(height: 14),
            TrackLine(v.$2, height: 6),
          ]),
        ),
      ),
    ),
  );
  void close() {
    if (showing) nav.pop();
    showing = false;
  }

  try {
    final game = await GameLauncher(services).launch(rom, c, onStatus: (t, v) => status.value = (t, v));
    close();
    if (game != null && context.mounted) await push(context, PlayScreen(game: game));
  } on EmulatorMissing catch (e) {
    close();
    if (context.mounted) await _offerInstall(context, e.emulator);
  } catch (e) {
    close();
    if (context.mounted) showError(context, e);
  } finally {
    status.dispose();
  }
}

Future<void> _offerInstall(BuildContext context, Emulator emu) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialog) => CcDialog(
      kicker: 'Emulator needed',
      title: 'Install ${emu.name}?',
      body: Text('${emu.name} plays this console here. Install it, then tap the game again.',
          style: CcType.body(13, color: Cc.dim)),
      actions: [
        CcButton('Not now', () => Navigator.pop(dialog, false), kind: CcButtonKind.outline),
        CcButton('Install', () => Navigator.pop(dialog, true), kind: CcButtonKind.accent, icon: Icons.download),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await context.services.installer.installEmulator(emu);
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
