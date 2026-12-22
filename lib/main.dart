import 'package:flutter/material.dart';

import 'app_services.dart';
import 'companion.dart';
import 'screens/home_screen.dart';
import 'ui/cc_widgets.dart';
import 'ui/pad_navigator.dart';
import 'ui/romm_widgets.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ConsoleCabinetApp());
}

/// The companion screen on a two-screen device's second display, started
/// by SecondScreen.kt in its own engine. Must stay in this file: Android
/// looks the entrypoint up in the app's main library.
@pragma('vm:entry-point')
void companionMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CompanionApp());
}

class ConsoleCabinetApp extends StatefulWidget {
  const ConsoleCabinetApp({super.key});

  @override
  State<ConsoleCabinetApp> createState() => _ConsoleCabinetAppState();
}

class _ConsoleCabinetAppState extends State<ConsoleCabinetApp> with WidgetsBindingObserver {
  AppServices? _services;
  final _appearance = AppearanceController.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appearance.addListener(_repaint);
    Cc.apply(_appearance.colorway, _appearance.brightness);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appearance.removeListener(_repaint);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => _appearance.platformChanged();

  /// The palette lives in statics, so every widget rebuilds when it changes,
  /// including const ones. State (tabs, scroll, routes) is kept.
  void _repaint() {
    if (!mounted) return;
    setState(() {});
    void mark(Element e) {
      e.markNeedsBuild();
      e.visitChildren(mark);
    }

    (context as Element).visitChildren(mark);
  }

  void _ready(AppServices s) {
    _appearance.set(
      colorway: Colorway.byName(s.settings.colorway),
      mode: AppearanceMode.byName(s.settings.appearance),
    );
    setState(() => _services = s);
  }

  final _navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    final services = _services;
    return MaterialApp(
      title: 'Console Cabinet',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // The services and the page background sit above the Navigator, so
      // every pushed screen can reach them.
      navigatorKey: _navigator,
      builder: (context, child) => Stack(fit: StackFit.expand, children: [
        ColoredBox(color: Cc.bg),
        // Controller navigation and its focus highlight sit over every screen.
        PadNavigator(
          navigatorKey: _navigator,
          child: services != null ? AppScope(services: services, child: child!) : child!,
        ),
      ]),
      home: _Startup(onReady: _ready),
    );
  }
}

class _Startup extends StatefulWidget {
  const _Startup({required this.onReady});
  final ValueChanged<AppServices> onReady;

  @override
  State<_Startup> createState() => _StartupState();
}

class _StartupState extends State<_Startup> {
  late Future<AppServices> _future = _start();

  Future<AppServices> _start() => AppServices.start()..then(widget.onReady, onError: (_) {});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppServices>(
      future: _future,
      builder: (context, snap) {
        // Wait until AppScope is in place above the Navigator.
        final scoped = AppScope.maybeOf(context);
        if (scoped != null) return HomeScreen(services: scoped);
        if (snap.hasError) {
          return Scaffold(
            backgroundColor: Cc.bg,
            body: EmptyState(
              'Could not start Console Cabinet.\n${snap.error}',
              title: 'Something went wrong',
              action: 'Try again',
              onAction: () => setState(() => _future = _start()),
            ),
          );
        }
        return Scaffold(
          backgroundColor: Cc.bg,
          body: const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            CcGlyph(width: 44),
            SizedBox(height: 24),
            SizedBox(width: 140, child: TrackLine(null, height: 4)),
          ])),
        );
      },
    );
  }
}
