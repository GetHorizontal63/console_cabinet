import 'dart:io';

import 'package:flutter/widgets.dart';

import '../models/catalog.dart';
import '../romm/romm_models.dart';
import 'native_bridge.dart';
import 'settings.dart';

/// Android, two-screen devices (AYN Thor, Retroid Pocket DS and the like):
/// keeps Console Cabinet's companion screen on the second display in step
/// with the main one. While browsing it shows the game that's open (cover,
/// details, summary); while a single-screen game plays it shows what's
/// playing. For two-screen consoles (DS, 3DS, Wii U, or any game set to it)
/// the launcher closes it so the emulator can use that screen, and it comes
/// back when Console Cabinet does.
class CompanionController extends ChangeNotifier {
  CompanionController(this.settings);
  final Settings settings;

  List<DisplayInfo> displays = const [];
  AppLifecycleListener? _life;
  static const _idle = <String, Object?>{'mode': 'idle'};
  Map<String, Object?> _state = _idle;

  /// Open game pages, most recent last: closing one shows the one under it.
  final _pages = <(Object, Map<String, Object?>)>[];
  bool _started = false;

  /// A second built-in screen was found.
  bool get hasSecondScreen => displays.any((d) => d.secondary);

  DisplayInfo? get secondScreen => displays.where((d) => d.secondary).firstOrNull;

  bool get active => hasSecondScreen && settings.useSecondScreen;

  Future<void> start() async {
    if (!Platform.isAndroid || _started) return;
    _started = true;
    NativeBridge.onDisplaysChanged = refresh;
    // Coming back from a game that took the second screen: show it again.
    _life = AppLifecycleListener(onResume: _apply);
    await refresh();
  }

  Future<void> refresh() async {
    displays = await NativeBridge.displays();
    notifyListeners();
    await _apply();
  }

  Future<void> setEnabled(bool v) async {
    await settings.setUseSecondScreen(v);
    notifyListeners();
    await _apply();
  }

  Future<void> _apply() async {
    if (!Platform.isAndroid) return;
    if (active) {
      await NativeBridge.showCompanion(_state);
    } else {
      await NativeBridge.hideCompanion();
    }
  }

  /// The game page [page] shows [rom]. [cover] is a local file (the image
  /// cache's copy) so the companion needs no server connection.
  void showGame(Object page, Rom rom, {Console? console, String? cover}) {
    final state = <String, Object?>{
      'mode': 'game',
      'title': rom.name,
      'console': console?.name ?? rom.platformName,
      'year': rom.releaseYear,
      'genres': rom.genres.take(3).join(' · '),
      'developer': rom.developers.firstOrNull,
      'summary': rom.summary,
      'cover': cover,
      'screenshots': const <String>[],
      'achievements': rom.achievements.length,
    };
    _pages
      ..removeWhere((e) => identical(e.$1, page))
      ..add((page, state));
    _state = state;
    _apply();
  }

  /// The game page [page] closed: show the page under it, or the idle view.
  void closePage(Object page) {
    final top = _pages.lastOrNull;
    _pages.removeWhere((e) => identical(e.$1, page));
    if (top == null || !identical(top.$1, page)) return;
    _state = _pages.lastOrNull?.$2 ?? _idle;
    _apply();
  }

  @override
  void dispose() {
    _life?.dispose();
    super.dispose();
  }
}
