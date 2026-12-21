import 'package:flutter/material.dart';

import 'app_services.dart';
import 'screens/home_screen.dart';
import 'ui/romm_widgets.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ConsoleCabinetApp());
}

class ConsoleCabinetApp extends StatefulWidget {
  const ConsoleCabinetApp({super.key});

  @override
  State<ConsoleCabinetApp> createState() => _ConsoleCabinetAppState();
}

class _ConsoleCabinetAppState extends State<ConsoleCabinetApp> {
  AppServices? _services;

  @override
  Widget build(BuildContext context) {
    final services = _services;
    return MaterialApp(
      title: 'Console Cabinet',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      themeMode: ThemeMode.dark,
      // The services and the ambient glow sit above the Navigator, so every
      // pushed screen can reach them.
      builder: (context, child) => Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Cc.black),
        const GridBackground(),
        if (services != null) AppScope(services: services, child: child!) else child!,
      ]),
      home: _Startup(onReady: (s) => setState(() => _services = s)),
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
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Could not start Console Cabinet.\n${snap.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => setState(() => _future = _start()),
                    child: const Text('Try again'),
                  ),
                ]),
              ),
            ),
          );
        }
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      },
    );
  }
}
