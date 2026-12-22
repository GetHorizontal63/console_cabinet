import 'dart:async';

import 'models/catalog.dart';
import 'romm/rom_download_queue.dart';
import 'romm/romm_client.dart';
import 'romm/romm_session.dart';
import 'romm/romm_store.dart';
import 'services/app_updater.dart';
import 'services/catalog_service.dart';
import 'services/companion.dart';
import 'services/installer.dart';
import 'services/native_bridge.dart';
import 'services/esde.dart';
import 'services/pc_library.dart';
import 'services/readiness.dart';
import 'services/settings.dart';
import 'services/user_file_importer.dart';

/// Everything the screens need, created once at startup.
class AppServices {
  AppServices._({
    required this.loaded,
    required this.settings,
    required this.catalogService,
    required this.rommStore,
  })  : installer = Installer(settings),
        updater = AppUpdater(settings),
        companion = CompanionController(settings),
        pc = PcLibrary(settings) {
    session = RommSession(rommStore, () => catalog);
    downloads = RomDownloadQueue(session);
  }

  LoadedCatalog loaded;
  final Settings settings;
  final CatalogService catalogService;
  final Installer installer;
  final AppUpdater updater;

  /// Android two-screen devices: the companion screen on the second display.
  final CompanionController companion;

  /// Windows: installed Steam, GOG and Epic games.
  final PcLibrary pc;

  /// The user's own RomM server: connection and saved settings, the shared
  /// library session, and the download queue.
  final RommStore rommStore;
  late final RommSession session;
  late final RomDownloadQueue downloads;

  Catalog get catalog => loaded.catalog..userEmulators = _userEmulators;

  List<UserEmulator> _userEmulators = const [];

  /// Adds, replaces (same id) or, with [remove], deletes an emulator the
  /// user added. Per-console and per-game picks of a removed one fall back
  /// to automatic.
  Future<void> saveUserEmulator(UserEmulator u, {bool remove = false}) async {
    final list = [..._userEmulators.where((x) => x.id != u.id), if (!remove) u];
    await settings.setUserEmulators(list);
    _userEmulators = list;
    if (remove) {
      for (final c in catalog.consoles) {
        if (settings.emulatorFor(c.id) == u.id) await settings.setEmulatorFor(c.id, null);
      }
    }
  }
  UserFileImporter get importer => UserFileImporter(catalog, settings);

  /// The last readiness scan, by console id (empty until the first finishes).
  Map<String, ConsoleCheck> readiness = const {};
  Future<void>? _scanning;

  /// Looks for each console's emulators and files again. A call made while
  /// a scan runs waits for that scan.
  Future<void> scanReadiness() => _scanning ??= () async {
        try {
          readiness = await ReadinessScanner(catalog, settings).scanAll();
        } catch (_) {
          // A failed scan keeps the last result.
        } finally {
          _scanning = null;
        }
      }();

  static Future<AppServices> start() async {
    NativeBridge.init();
    final settings = await Settings.load();
    final store = await RommStore.load();
    store.esdeRomsRoot = await EsDe.romDirectory();
    final service = CatalogService();
    final s = AppServices._(loaded: await service.load(), settings: settings, catalogService: service, rommStore: store);
    s._userEmulators = settings.userEmulators;
    await s.downloads.restoreHistory();
    unawaited(s.companion.start());
    await s.updater.init();
    final cfg = await store.config();
    if (cfg != null) s.session.use(RommClient(cfg));
    return s;
  }

  /// Loads the RomM user and platforms after launch. A rejected sign-in
  /// forgets the credentials; returns false in that case.
  Future<bool> startSession() async {
    if (!session.connected) return true;
    try {
      await session.refreshSession();
    } on RommException catch (e) {
      if (e.code == 401) {
        await signOut();
        return false;
      }
      session.sessionError = e.message;
    } catch (e) {
      session.sessionError = "Can't reach server: $e";
    }
    await session.rescan();
    return true;
  }

  Future<void> signOut() async {
    downloads.cancelAll();
    await rommStore.signOut();
    session.use(null);
  }

  Future<void> refreshCatalog() async => loaded = await catalogService.load();
}
