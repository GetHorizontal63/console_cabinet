import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui/cc_widgets.dart';
import 'ui/theme.dart';

/// Console Cabinet's companion screen: the second display of a two-screen
/// device, run by its own Flutter engine (see SecondScreen.kt and
/// lib/services/companion.dart). It only shows; buttons and the controller
/// stay with the main screen.
///
/// States sent by the main app:
///  idle     nothing open: the app's mark and a hint
///  game     a game page is open: cover, title, details, summary
///  playing  a game is running on the main screen: what's playing, for how long
class CompanionApp extends StatefulWidget {
  const CompanionApp({super.key});

  @override
  State<CompanionApp> createState() => _CompanionAppState();
}

class _CompanionAppState extends State<CompanionApp> {
  static const _ch = MethodChannel('console_cabinet/companion');
  Map<Object?, Object?> _state = const {'mode': 'idle'};
  DateTime? _playingSince;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _loadLook();
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'state' && call.arguments is Map) _set(call.arguments as Map);
      return null;
    });
    _ch.invokeMethod<Map>('ready').then((m) {
      if (m != null) _set(m);
    }).catchError((_) {});
  }

  /// Same colourway and light/dark mode as the main screen.
  Future<void> _loadLook() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      AppearanceController.instance.set(
        colorway: Colorway.byName(prefs.getString('colorway')),
        mode: AppearanceMode.byName(prefs.getString('appearance')),
      );
      Cc.apply(AppearanceController.instance.colorway, AppearanceController.instance.brightness);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _set(Map m) {
    final playing = m['mode'] == 'playing';
    final prev = _state;
    setState(() {
      // "Playing" only names the game; keep the cover and details from the
      // game page it was started from.
      _state = playing && prev['title'] == m['title'] ? {...prev, ...m} : m;
      if (playing) {
        _playingSince ??= DateTime.now();
        _clock ??= Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
      } else {
        _playingSince = null;
        _clock?.cancel();
        _clock = null;
      }
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  String? _s(String k) {
    final v = _state[k];
    return v == null || '$v'.trim().isEmpty ? null : '$v';
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: Cc.bg,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: KeyedSubtree(
              key: ValueKey('${_state['mode']}|${_state['title']}'),
              child: switch (_state['mode']) {
                'game' || 'playing' => _game(context),
                _ => _idle(),
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _idle() => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CcGlyph(width: 54),
          const SizedBox(height: 18),
          TrackedText('CONSOLE CABINET', style: CcType.kicker(11, color: Cc.fg)),
          const SizedBox(height: 8),
          Text(_s('hint') ?? 'Open a game to see it here.', style: CcType.body(12, color: Cc.mute)),
        ]),
      );

  Widget _game(BuildContext context) {
    final playing = _state['mode'] == 'playing';
    final cover = _s('cover');
    final since = _playingSince;
    final mins = since == null ? 0 : DateTime.now().difference(since).inMinutes;
    final details = [
      _s('console'),
      _s('year'),
      _s('developer'),
    ].whereType<String>().join(' · ');
    final art = cover != null && File(cover).existsSync()
        ? Image.file(File(cover), fit: BoxFit.contain, alignment: Alignment.topCenter)
        : Container(color: Cc.raised);
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > box.maxHeight * 1.15;
      final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        TrackedText(playing ? (mins > 0 ? 'NOW PLAYING · $mins MIN' : 'NOW PLAYING') : 'SELECTED',
            style: CcType.kicker(9, color: Cc.accent)),
        const SizedBox(height: 8),
        TrackedText((_s('title') ?? '').toUpperCase(),
            maxLines: 3, overflow: TextOverflow.ellipsis, style: CcType.display(wide ? 26 : 22)),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(details, style: CcType.body(12, color: Cc.dim)),
        ],
        if (_s('genres') != null) ...[
          const SizedBox(height: 4),
          Text(_s('genres')!, style: CcType.body(11, color: Cc.mute)),
        ],
        if (_s('summary') != null) ...[
          const SizedBox(height: 14),
          Text(_s('summary')!,
              maxLines: wide ? 9 : 6, overflow: TextOverflow.ellipsis, style: CcType.body(12, color: Cc.body)),
        ],
      ]);
      return Padding(
        padding: const EdgeInsets.all(20),
        child: wide
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: box.maxWidth * 0.32, child: art),
                const SizedBox(width: 22),
                Expanded(child: SingleChildScrollView(child: text)),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(flex: 5, child: art),
                const SizedBox(height: 16),
                Expanded(flex: 4, child: SingleChildScrollView(child: text)),
              ]),
      );
    });
  }
}
