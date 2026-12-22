import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/catalog.dart';
import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../services/companion.dart';
import '../../services/game_launcher.dart';
import '../../ui/add_emulator_dialog.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';

/// One game: versions, download / delete, RomM tracking, RetroAchievements,
/// summary, screenshots and files.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.romId, this.versionIds = const []});
  final int romId;

  /// Other ROM ids for the same game on the same console.
  final List<int> versionIds;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  late int _selectedId = widget.romId;
  final _details = <int, Rom>{};
  List<int> _allIds = const [];
  String? _error;
  String? _toast;
  bool _syncing = false;
  bool _readMore = false;
  RomUserProps? _props;
  int? _propsFor;

  @override
  void initState() {
    super.initState();
    _allIds = [widget.romId];
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  /// Loads the opened ROM, then every version: ids passed in plus RomM's own siblings.
  Future<void> _load() async {
    final api = context.romm.client;
    if (api == null) {
      setState(() => _error = 'Not connected to RomM.');
      return;
    }
    try {
      final first = await api.rom(widget.romId);
      if (!mounted) return;
      setState(() => _details[widget.romId] = first);
      final ids = <int>{widget.romId, ...widget.versionIds, ...first.siblingIds}.toList();
      final rest = await Future.wait(ids
          .where((id) => !_details.containsKey(id))
          .map((id) => api.rom(id).then<Rom?>((r) => r).catchError((_) => null)));
      if (!mounted) return;
      for (final r in rest.whereType<Rom>()) {
        _details[r.id] = r;
      }
      // Only keep siblings that really are the same title (RomM siblings can include DLC and variants).
      final key = GameKeys.groupKey(first);
      setState(() {
        _allIds = ids.where((id) {
          final d = _details[id];
          return d != null &&
              d.platformId == first.platformId &&
              (widget.versionIds.contains(id) || id == widget.romId || GameKeys.groupKey(d) == key);
        }).toList();
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// Applies a tracking change straight away, then syncs it to RomM.
  Future<void> _update(Rom r, Map<String, Object?> change, RomUserProps local, {bool lastPlayed = false}) async {
    final before = _props;
    setState(() => _props = local);
    try {
      final saved = await context.romm.client!.updateRomUser(r.id, change, updateLastPlayed: lastPlayed);
      if (!mounted) return;
      setState(() {
        _props = saved;
        _details[r.id] = r.withUser(saved);
        if (_toast?.startsWith("Couldn't") ?? false) _toast = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _props = before;
          _toast = "Couldn't update RomM: $e";
        });
      }
    }
  }

  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  Future<void> _sync() async {
    final s = context.romm;
    final user = s.user;
    if (user == null) return;
    _set(() => _syncing = true);
    try {
      await s.client!.refreshAchievements(user.id);
      s.setUser(await s.client!.me());
    } catch (e) {
      _set(() => _toast = "Couldn't sync achievements: $e");
    }
    _set(() => _syncing = false);
  }

  Future<void> _confirmDelete(Rom rom) async {
    final q = context.downloads;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => CcDialog(
        kicker: rom.name,
        title: 'Delete from device?',
        body: Text("Removes the files this app downloaded for ${rom.name}. Your RomM library isn't affected.",
            style: CcType.body(12, color: Cc.dim)),
        actions: [
          CcButton('Cancel', () => Navigator.pop(ctx, false), height: 38, fontSize: 10),
          CcButton('Delete', () => Navigator.pop(ctx, true), kind: CcButtonKind.accent, height: 38, fontSize: 10),
        ],
      ),
    );
    if (ok != true) return;
    final done = await q.deleteLocal(rom.id);
    if (!done) _set(() => _toast = "Couldn't delete every file");
  }

  int? _companionFor;
  CompanionController? _companion;

  /// Two-screen devices: the companion screen shows this game.
  Future<void> _toCompanion(Rom r, Console? console) async {
    if (!mounted) return;
    final companion = _companion = context.services.companion;
    if (!companion.active) return;
    final s = context.romm;
    final url = s.coverFor(r);
    String? path;
    if (url != null) {
      try {
        path = (await s.imageFile(url)).path;
      } catch (_) {}
    }
    if (mounted && _selectedId == r.id) companion.showGame(this, r, console: console, cover: path);
  }

  @override
  void dispose() {
    _companion?.closePage(this);
    super.dispose();
  }

  /// Which emulator plays this game: the console's (automatic) or one picked for it.
  Future<void> _pickEmulator(Rom r, Console c, String? id) async {
    final services = context.services;
    if (id == _addEmulatorChoice) {
      final u = await showAddEmulator(context, services, console: c);
      if (u == null) return;
      await services.saveUserEmulator(u);
      id = u.id;
    }
    await services.settings.setEmulatorForGame(r.id, id);
    _set(() {});
  }

  static const _addEmulatorChoice = '+add';

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final r = _details[_selectedId];
      if (r == null) {
        return PushedFrame(
          active: ShellTab.library,
          child: _error != null
              ? EmptyState(_error!, title: "Couldn't load this game", action: 'Back', onAction: () => Navigator.of(context).pop())
              : const Loading(),
        );
      }
      final s = context.romm;
      if (_propsFor != r.id) {
        _propsFor = r.id;
        _props = r.user;
      }
      final versions = _allIds.map((id) => _details[id]).whereType<Rom>().toList()..sort(GameKeys.compareVersions);
      final console = s.consoleForPlatform(r.platformId);
      if (_companionFor != r.id) {
        _companionFor = r.id;
        WidgetsBinding.instance.addPostFrameCallback((_) => _toCompanion(r, console));
      }
      final v = _View(
        state: this,
        rom: r,
        versions: versions,
        console: console,
        cover: s.coverFor(r),
        own: s.ownership([r, ...versions.where((x) => x.id != r.id)], console?.id),
        props: _props ?? r.user,
      );
      return PushedFrame(
        active: ShellTab.library,
        child: isWide(context) ? v.desktop(context) : v.mobile(context),
      );
    });
  }
}

/// The game page's sections, laid out once for desktop and once for mobile.
class _View {
  _View({
    required this.state,
    required this.rom,
    required this.versions,
    required this.console,
    required this.cover,
    required this.own,
    required this.props,
  });

  final _GameScreenState state;
  final Rom rom;
  final List<Rom> versions;
  final Console? console;
  final String? cover;
  final Ownership own;
  final RomUserProps props;

  void _update(Map<String, Object?> change, RomUserProps local, {bool lastPlayed = false}) =>
      state._update(rom, change, local, lastPlayed: lastPlayed);

  String get _shortName => console?.shortName ?? rom.platformName;
  String get _byline =>
      [...rom.developers.take(1), if (rom.releaseYear != null) '${rom.releaseYear}'].join(' · ');
  int get _versionIndex => math.max(0, versions.indexWhere((x) => x.id == rom.id));

  List<(String, String)> get _shields => [
        if (rom.regions.isNotEmpty) (rom.regions.first, 'Region'),
        (formatBytes(rom.sizeBytes), 'Size'),
        if (rom.score != null) ('${rom.score}', 'Score') else if (rom.files.length > 1) ('${rom.files.length}', 'Files'),
      ];

  // ------------------------------------------------------------------ desktop

  Widget desktop(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // This is built before PushedFrame narrows the page to the content
    // column, so measure that column, not the whole window: on wide
    // monitors the window width pushed the box art off the right edge.
    final w = DesktopWidth.widthFor(size.width);
    final h = size.height.clamp(760.0, 960.0).toDouble();
    final artW = (w * 0.18).clamp(200.0, 300.0).toDouble();
    final artH = artW * 4 / 3;
    final infoLeft = (w * 0.1).clamp(40.0, 260.0).toDouble();
    final textLeft = infoLeft + 72;
    // Versions / file column right of the art, when there's room for it;
    // otherwise it goes under the actions.
    const railW = 200.0;
    final showRail = w >= 1200;
    // The art column (accent strip; the cover hangs 20 px left of it) sits
    // right of centre, never so far right that the cover or the versions
    // column leave the page, and never so far left that it covers the text.
    final maxCol = showRail ? w - 40 - railW - 60 - artW : w - 40 - artW + 20;
    final colLeft = math.min(maxCol, math.max(w * 0.51, textLeft + 340 + 68)).toDouble();
    final infoW = math.min(520.0, colLeft - 20 - 48 - textLeft).toDouble();
    final railLeft = colLeft + artW + 60;

    final hero = SizedBox(
      height: h,
      child: Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.6, -0.4),
                radius: 1.0,
                colors: [Color.lerp(Cc.bg, Cc.glowTop, 0.8)!, Cc.bg],
              ),
            ),
          ),
        ),
        Positioned.fill(child: GuideLines(xs: const [0.139, 0.694], ys: const [262], height: h)),
        // Accent column holding the box art.
        Positioned(left: colLeft, top: 0, width: artW - 40, height: h, child: ColoredBox(color: Cc.accent)),
        Positioned(
          left: colLeft - 20,
          top: 250,
          width: artW,
          height: artH,
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: Cc.fgA(0.12)),
              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 60, offset: Offset(0, 30))],
            ),
            child: CoverArt(cover, title: rom.name),
          ),
        ),
        // Info and actions.
        Positioned(left: infoLeft, top: 216, child: CodeLabel('ROM ${rom.id} ▾')),
        Positioned(
          left: textLeft,
          top: 236,
          width: infoW,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const TargetDot(),
              const SizedBox(width: 14),
              Flexible(
                child: TrackedText(_shortName.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.display(48)),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(left: 30, top: 30),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (_byline.isNotEmpty) TrackedText(_byline.toUpperCase(), style: CcType.kicker(13, color: Cc.fg)),
                const SizedBox(height: 8),
                TrackedText(rom.name.toUpperCase(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: CcType.display(rom.name.length > 40 ? 24 : 32)),
                const SizedBox(height: 12),
                Container(width: 200, height: 2, color: Cc.accent),
                ..._summary(context, lines: 4),
                const SizedBox(height: 22),
                Row(children: [for (final (a, b) in _shields) Padding(padding: const EdgeInsets.only(right: 12), child: Shield(a, b))]),
                const SizedBox(height: 28),
                _actions(context, mobile: false),
                if (!showRail) ...[const SizedBox(height: 28), _versionSide(context)],
              ]),
            ),
          ]),
        ),
        if (showRail) Positioned(left: railLeft, top: 300, width: railW, child: _versionSide(context)),
      ]),
    );

    final w2 = w - infoLeft * 2;
    return ListView(padding: EdgeInsets.zero, children: [
      hero,
      const SizedBox(height: 20),
      const SectionRule('Tracking & achievements'),
      const SizedBox(height: 40),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: infoLeft),
        child: w2 >= 900
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 49, child: _tracking(context, mobile: false)),
                const SizedBox(width: 60),
                Expanded(flex: 51, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _achievements(context, mobile: false))),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _tracking(context, mobile: false),
                const SizedBox(height: 40),
                ..._achievements(context, mobile: false),
              ]),
      ),
      ..._about(context, infoLeft, mobile: false),
      const SizedBox(height: 120),
    ]);
  }

  /// Format and size; the game's title is shown above, never its file name.
  String get _fileLine => [
        if (rom.multiFile) '${rom.files.length} files' else if (rom.fsExtension.isNotEmpty) rom.fsExtension.toUpperCase(),
        formatBytes(rom.sizeBytes),
      ].join(' · ');

  Widget _versionSide(BuildContext context) {
    if (versions.length > 1) {
      return Align(
        alignment: Alignment.topLeft,
        child: VersionRail(
          title: 'Versions · ${versions.length}',
          labels: [for (final x in versions) versionLabel(x)],
          index: _versionIndex,
          onChanged: (i) => state._set(() => state._selectedId = versions[i].id),
          footer: _fileLine,
        ),
      );
    }
    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 200,
        child: Column(children: [
          TrackedText('FILE', style: CcType.kicker(8, color: Cc.dim)),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: Cc.accent))),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: TrackedText(versionLabel(rom).toUpperCase(), style: CcType.kicker(19, color: Cc.fg, weight: FontWeight.w800)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(_fileLine,
              textAlign: TextAlign.center, style: CcType.body(10.5, color: Cc.mute)),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------ mobile

  Widget mobile(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    final heroH = 400.0 + top;
    final artW = (w * 0.46).clamp(150.0, 220.0).toDouble();
    return ListView(
      padding: EdgeInsets.only(bottom: PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
      children: [
        SizedBox(
          height: heroH,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.4, -0.4),
                    colors: [Color.lerp(Cc.bg, Cc.glowTop, 0.8)!, Cc.bg],
                  ),
                ),
              ),
            ),
            Positioned(left: w * 0.605, top: 0, right: 0, height: heroH, child: ColoredBox(color: Cc.accent)),
            Positioned(left: 0, right: 0, top: top + 140, height: 1, child: ColoredBox(color: Cc.lineFaint)),
            Positioned(
              right: w * 0.067,
              top: top + 74,
              width: artW,
              height: artW * 4 / 3,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Cc.fgA(0.12)),
                  boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 50, offset: Offset(0, 24))],
                ),
                child: CoverArt(cover, title: rom.name),
              ),
            ),
            Positioned(left: 20, top: top + 108, child: CodeLabel('ROM ${rom.id} ▾')),
            Positioned(
              left: 18,
              top: top + 126,
              width: w * 0.42,
              child: Row(children: [
                const TargetDot(size: 14),
                const SizedBox(width: 10),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: TrackedText(_shortName.toUpperCase(), style: CcType.display(34)),
                  ),
                ),
              ]),
            ),
            Positioned(
              left: 20,
              top: top + 190,
              width: w * 0.42,
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (a, b) in _shields.take(2)) Shield(a, b, width: 44),
              ]),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_byline.isNotEmpty) TrackedText(_byline.toUpperCase(), style: CcType.kicker(10, color: Cc.fg)),
            const SizedBox(height: 6),
            TrackedText(rom.name.toUpperCase(), style: CcType.display(rom.name.length > 30 ? 21 : 26)),
            const SizedBox(height: 10),
            Container(width: 140, height: 2, color: Cc.accent),
            ..._summary(context, lines: 3),
            if (versions.length > 1) ...[
              const SizedBox(height: 18),
              TrackedText('VERSIONS · ${versions.length}', style: CcType.kicker(7.5, color: Cc.dim)),
              const SizedBox(height: 4),
              UnderlineTabs<int>(
                size: 11,
                items: [for (final x in versions) TabItem(x.id, versionLabel(x))],
                selected: rom.id,
                onSelected: (id) => state._set(() => state._selectedId = id),
              ),
            ],
            const SizedBox(height: 18),
            _actions(context, mobile: true),
          ]),
        ),
        const SizedBox(height: 36),
        const SectionRule('Tracking', size: 11.5),
        const SizedBox(height: 24),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: _tracking(context, mobile: true)),
        const SizedBox(height: 36),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _achievements(context, mobile: true)),
        ),
        ..._about(context, 18, mobile: true),
      ],
    );
  }

  // ------------------------------------------------------------------ shared sections

  List<Widget> _summary(BuildContext context, {required int lines}) {
    final summary = rom.summary?.trim();
    if (summary == null || summary.isEmpty) return const [];
    final long = summary.length > lines * 70;
    final open = state._readMore;
    return [
      const SizedBox(height: 16),
      Text(summary,
          maxLines: open ? null : lines,
          overflow: open ? null : TextOverflow.ellipsis,
          style: CcType.body(12.5)),
      if (long)
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36)),
          onPressed: () => state._set(() => state._readMore = !open),
          child: TrackedText(open ? 'SHOW LESS' : 'READ MORE', style: CcType.label(10.5, color: Cc.accent)),
        ),
    ];
  }

  Widget _actions(BuildContext context, {required bool mobile}) {
    final s = context.romm;
    final q = context.downloads;
    final job = q.activeFor(rom.id);
    final c = console;
    final bh = mobile ? 46.0 : 42.0;
    final fs = mobile ? 10.0 : 10.5;

    final markPlayed = CcButton(mobile ? 'Mark played' : 'Mark as played', () {
      _update({'now_playing': true}, props.copyWith(nowPlaying: true), lastPlayed: true);
      state._set(() => state._toast = 'Marked as played');
    }, height: bh, fontSize: fs, expand: mobile);

    Widget main;
    if (c == null) {
      main = Text("This console isn't one of the supported download targets.", style: CcType.body(12, color: Cc.warn));
    } else if (job != null) {
      main = Plate(
        edge: true,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TrackedText(
                (job.total > 0 ? '${job.phase} · ${formatBytes(job.done)} of ${formatBytes(job.total)}' : job.phase)
                    .toUpperCase(),
                style: CcType.kicker(8, color: Cc.fg),
              ),
              const SizedBox(height: 6),
              TrackLine(job.progress),
            ]),
          ),
          const SizedBox(width: 10),
          CcIconBox(Icons.close, () => q.cancel(rom.id), tooltip: 'Cancel download', size: 34),
        ]),
      );
    } else if (own.exact) {
      final installed = s.store.installedFor(rom.id) != null;
      main = Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        CcButton('Play', () => playGame(context, rom, c), kind: CcButtonKind.accent, icon: Icons.play_arrow, height: bh, fontSize: fs),
        CcButton('Re-download', () => downloadRom(context, rom, c.id), height: bh, fontSize: fs),
        if (installed)
          CcIconBox(Icons.delete_outline, () => state._confirmDelete(rom), tooltip: 'Delete from device', size: bh),
      ]);
    } else {
      final get = CcButton(
        versions.length > 1 && !mobile ? 'Download this version' : 'Download',
        () => downloadRom(context, rom, c.id),
        kind: CcButtonKind.accent,
        height: bh,
        fontSize: fs,
        expand: mobile,
      );
      main = mobile
          ? Row(children: [Expanded(child: get), const SizedBox(width: 10), Expanded(child: markPlayed)])
          : Row(children: [get, const SizedBox(width: 10), markPlayed]);
    }

    final notes = <String>[
      if (mobile) formatBytes(rom.sizeBytes),
      if (c != null) 'saves to ${s.folderFor(c)}',
      if (c != null && s.unzipFor(c)) 'unzips archives',
      if (!own.exact && own.here) 'another version is already on this device',
      if (own.elsewhere.isNotEmpty)
        'already on this device for ${own.elsewhere.map((id) => s.consoleById(id)?.shortName ?? id).join(', ')}',
    ];
    final note = notes.join(' · ');
    final toast = state._toast;
    final showsMark = c != null && job == null && !own.exact;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      main,
      if (!showsMark) ...[const SizedBox(height: 10), markPlayed],
      if (c != null) ...[const SizedBox(height: 12), _playsIn(context, c, mobile: mobile)],
      if (note.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(note[0].toUpperCase() + note.substring(1), style: CcType.body(mobile ? 10.5 : 11, color: Cc.mute)),
      ],
      if (toast != null) ...[
        const SizedBox(height: 8),
        Text(toast, style: CcType.body(11.5, color: toast.startsWith("Couldn't") ? Cc.error : Cc.accent)),
      ],
    ]);
  }

  /// "Plays in" for this game: the console's emulator unless one is picked
  /// here, plus, on a two-screen device, who gets the second screen.
  Widget _playsIn(BuildContext context, Console c, {required bool mobile}) {
    final services = context.services;
    final os = HostOs.current;
    final emus = services.catalog.emulatorsFor(c, os);
    final launcher = GameLauncher(services);
    final picked = services.settings.emulatorForGame(rom.id);
    final pickedValid = emus.any((e) => e.id == picked);
    final consoleEmu = launcher.emulatorFor(c);
    final now = launcher.emulatorFor(c, rom: rom);
    final label = now == null ? 'No emulator yet' : now.name;
    final fs = mobile ? 9.5 : 10.0;
    final companion = services.companion;
    final dual = services.settings.secondScreenForGame(rom.id) ?? c.dualScreen;
    return Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      TrackedText('PLAYS IN', style: CcType.kicker(8, color: Cc.dim)),
      PopupMenuButton<String>(
        tooltip: 'Emulator for this game',
        color: Cc.raised,
        onSelected: (id) => state._pickEmulator(rom, c, id.isEmpty ? null : id),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: '',
            child: Text('Same as ${c.shortName}${consoleEmu == null ? '' : ' (${consoleEmu.name})'}',
                style: CcType.body(12, color: Cc.fg)),
          ),
          const PopupMenuDivider(),
          for (final e in emus)
            PopupMenuItem(
              value: e.id,
              child: Text('${e.name}${e.user ? ' · yours' : ''}${pickedValid && e.id == picked ? '  ✓' : ''}',
                  style: CcType.body(12, color: Cc.fg)),
            ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _GameScreenState._addEmulatorChoice,
            child: Text('Add an emulator…', style: CcType.body(12, color: Cc.accent)),
          ),
        ],
        child: IgnorePointer(
          child: CcButton(pickedValid ? '$label · this game' : label, () {},
              trailingIcon: Icons.arrow_drop_down, height: 34, fontSize: fs),
        ),
      ),
      if (os == HostOs.android && companion.hasSecondScreen)
        CcButton(dual ? 'Second screen: emulator' : 'Second screen: Console Cabinet', () async {
          await services.settings.setSecondScreenForGame(rom.id, dual == c.dualScreen ? !dual : null);
          state._set(() {});
        }, icon: Icons.splitscreen, height: 34, fontSize: fs, selected: dual),
    ]);
  }

  Widget _tracking(BuildContext context, {required bool mobile}) {
    final statusRow = mobile
        ? Wrap(spacing: 8, runSpacing: 8, children: [
            for (final st in PlayStatus.values)
              InkWell(
                onTap: () => _setStatus(st),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: props.status == st ? Cc.accent : Colors.transparent,
                    border: Border.all(color: props.status == st ? Cc.accent : Cc.fgA(0.2)),
                  ),
                  child: TrackedText(st.label.toUpperCase(),
                      style: CcType.label(9.5, color: props.status == st ? Cc.onAccent : Cc.fg)),
                ),
              ),
          ])
        : Wrap(spacing: 18, runSpacing: 10, children: [
            for (final st in PlayStatus.values)
              InkWell(
                onTap: () => _setStatus(st),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: IntrinsicWidth(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      TrackedText(st.label.toUpperCase(),
                          style: CcType.label(11, color: props.status == st ? Cc.fg : Cc.mute)),
                      const SizedBox(height: 6),
                      Container(height: 2, color: props.status == st ? Cc.accent : Colors.transparent),
                    ]),
                  ),
                ),
              ),
          ]);

    final difficulty = TrackSlider(
      label: 'Difficulty',
      value: props.difficulty,
      max: 10,
      format: (v) => '$v / 10',
      onCommit: (v) => _update({'difficulty': v}, props.copyWith(difficulty: v)),
    );
    final completion = TrackSlider(
      label: 'Completion',
      value: props.completion,
      max: 100,
      format: (v) => '$v%',
      onCommit: (v) => _update({'completion': v}, props.copyWith(completion: v)),
    );
    final bh = mobile ? 40.0 : 34.0;
    return Plate(
      padding: EdgeInsets.all(mobile ? 16 : 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          _flex(
            mobile,
            CcButton('Now playing', () => _update({'now_playing': !props.nowPlaying}, props.copyWith(nowPlaying: !props.nowPlaying)),
                selected: props.nowPlaying, height: bh, fontSize: 10, expand: mobile),
          ),
          const SizedBox(width: 10),
          _flex(
            mobile,
            CcButton('Backlog', () => _update({'backlogged': !props.backlogged}, props.copyWith(backlogged: !props.backlogged)),
                selected: props.backlogged,
                icon: props.backlogged ? Icons.bookmark : Icons.bookmark_border,
                height: bh,
                fontSize: 10,
                expand: mobile),
          ),
        ]),
        SizedBox(height: mobile ? 16 : 22),
        TrackedText('STATUS', style: CcType.kicker(mobile ? 7.5 : 8, color: Cc.dim)),
        const SizedBox(height: 8),
        statusRow,
        SizedBox(height: mobile ? 14 : 22),
        if (mobile) ...[completion, const SizedBox(height: 10), difficulty]
        else Row(children: [Expanded(child: difficulty), const SizedBox(width: 40), Expanded(child: completion)]),
        SizedBox(height: mobile ? 14 : 20),
        Row(children: [
          TrackedText('YOUR RATING', style: CcType.kicker(8, color: Cc.dim)),
          const SizedBox(width: 6),
          _Stars(props.rating, (v) => _update({'rating': v}, props.copyWith(rating: v))),
        ]),
      ]),
    );
  }

  Widget _flex(bool expand, Widget child) => expand ? Expanded(child: child) : child;

  void _setStatus(PlayStatus st) {
    final next = props.status == st ? null : st;
    _update({'status': next?.api}, props.copyWith(status: () => next));
  }

  List<Widget> _achievements(BuildContext context, {required bool mobile}) {
    final s = context.romm;
    final user = s.user;
    final progress = user?.raProgress.where((p) => p.romRaId != null && p.romRaId == rom.raId).firstOrNull;
    final canSync = user?.raUsername != null && rom.raId != null;
    final sync = canSync
        ? CcButton(state._syncing ? 'Syncing…' : 'Sync', state._syncing ? null : state._sync, height: 32, fontSize: 10)
        : null;
    if (rom.achievements.isEmpty) {
      return [
        Row(children: [
          Expanded(child: TrackedText('ACHIEVEMENTS', style: CcType.label(12, color: Cc.fg))),
          if (sync != null) sync,
        ]),
        const SizedBox(height: 10),
        Text(
          rom.raId == null
              ? "RomM hasn't matched this game to RetroAchievements."
              : 'No achievements listed for this game.',
          style: CcType.body(12),
        ),
      ];
    }
    final earned = rom.achievements.where((a) => progress?.earned.containsKey(a.badgeId) == true).toList();
    final pts = earned.fold<int>(0, (a, x) => a + x.points);
    final allPts = rom.achievements.fold<int>(0, (a, x) => a + x.points);
    final n = rom.achievements.length;
    final pct = earned.length * 100 ~/ n;
    return [
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        TrackedText('$pct%', style: CcType.display(mobile ? 40 : 54)),
        const SizedBox(width: 16),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TrackedText('${earned.length} OF $n UNLOCKED', style: CcType.label(mobile ? 10.5 : 12, color: Cc.fg)),
              Text('$pts / $allPts points · RetroAchievements', style: CcType.body(mobile ? 10 : 11, color: Cc.dim)),
            ]),
          ),
        ),
        if (sync != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: sync),
      ]),
      const SizedBox(height: 12),
      TrackLine(earned.length / n, dot: true, height: 12),
      if (user?.raUsername == null) ...[
        const SizedBox(height: 10),
        Text('Link your RetroAchievements username in Profile to track unlocks.', style: CcType.body(11.5, color: Cc.warn)),
      ],
      const SizedBox(height: 18),
      for (final a in rom.achievements)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _AchievementRow(a, progress?.earned[a.badgeId], progress?.hardcore.contains(a.badgeId) == true, mobile: mobile),
        ),
    ];
  }

  List<Widget> _about(BuildContext context, double side, {required bool mobile}) {
    final s = context.romm;
    final x = rom.extras;
    final hasGenres = rom.genres.isNotEmpty;
    final links = <Widget>[
      if (x.youtubeId != null)
        CcButton('Watch trailer', () => _open('https://www.youtube.com/watch?v=${x.youtubeId}'),
            icon: Icons.play_circle_outline, height: 38, fontSize: 10),
      if (x.manual != null && s.client?.resolveAsset(x.manual) != null)
        CcButton('Open manual', () => _open(s.client!.resolveAsset(x.manual)!),
            icon: Icons.menu_book_outlined, height: 38, fontSize: 10),
    ];
    final out = <Widget>[];
    if (hasGenres || x.hasFacts || links.isNotEmpty || x.hltb.isNotEmpty || rom.screenshots.isNotEmpty || rom.files.length > 1) {
      out.addAll([
        SizedBox(height: mobile ? 36 : 60),
        SectionRule('About', size: mobile ? 11.5 : 13),
        SizedBox(height: mobile ? 20 : 34),
      ]);
    }
    Widget pad(Widget c) => Padding(padding: EdgeInsets.symmetric(horizontal: side), child: c);
    if (hasGenres) {
      out.add(pad(Wrap(spacing: 8, runSpacing: 8, children: [
        for (final g in [...rom.genres, ...x.themes.where((t) => !rom.genres.contains(t))])
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(border: Border.all(color: Cc.fgA(0.2))),
            child: TrackedText(g.toUpperCase(), style: CcType.label(9.5, color: Cc.fg)),
          ),
      ])));
    }
    if (links.isNotEmpty) {
      out.addAll([const SizedBox(height: 20), pad(Wrap(spacing: 10, runSpacing: 10, children: links))]);
    }
    final facts = <(String, String)>[
      if (x.players != null) ('Players', x.players!),
      if (x.gameModes.isNotEmpty) ('Modes', x.gameModes.join(', ')),
      if (x.perspectives.isNotEmpty) ('Perspective', x.perspectives.join(', ')),
      if (x.companies.isNotEmpty) ('Made by', x.companies.take(4).join(', ')),
      if (rom.releaseEpoch != null) ('Released', _date(rom.releaseEpoch!)),
      if (x.franchises.isNotEmpty) ('Franchise', x.franchises.join(', ')),
      if (x.collections.isNotEmpty) ('Series', x.collections.take(3).join(', ')),
      if (x.ageRatings.isNotEmpty) ('Rated', x.ageRatings.take(4).join(' · ')),
      if (rom.regions.length > 1) ('Regions', rom.regions.join(', ')),
      if (x.altNames.isNotEmpty) ('Also known as', x.altNames.take(4).join(' · ')),
    ];
    if (facts.isNotEmpty) {
      out.addAll([
        const SizedBox(height: 28),
        pad(LayoutBuilder(builder: (context, c) {
          final cols = mobile ? 1 : (c.maxWidth >= 1100 ? 3 : 2);
          final cw = (c.maxWidth - (cols - 1) * 40) / cols;
          return Wrap(spacing: 40, runSpacing: 14, children: [
            for (final (k, v) in facts)
              SizedBox(
                width: cw,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: mobile ? 100 : 120,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: TrackedText(k.toUpperCase(), style: CcType.kicker(9.5, color: Cc.faint)),
                    ),
                  ),
                  Expanded(child: Text(v, style: CcType.body(mobile ? 12 : 13, color: Cc.text))),
                ]),
              ),
          ]);
        })),
      ]);
    }
    if (x.hltb.isNotEmpty) {
      out.addAll([
        const SizedBox(height: 28),
        pad(BlockHeader('How long to beat')),
        const SizedBox(height: 12),
        pad(Wrap(spacing: 28, runSpacing: 12, children: [
          for (final (label, h) in x.hltb)
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              TrackedText(h >= 10 ? '${h.round()} h' : '${h.toStringAsFixed(1)} h', style: CcType.display(mobile ? 24 : 30)),
              TrackedText(label.toUpperCase(), style: CcType.kicker(9.5, color: Cc.dim)),
            ]),
        ])),
      ]);
    }
    if (rom.screenshots.isNotEmpty) {
      final h = mobile ? 150.0 : 260.0;
      final shots = [for (final p in rom.screenshots) s.client?.resolveAsset(p)];
      out.addAll([
        const SizedBox(height: 28),
        pad(BlockHeader('Screenshots · ${shots.length}')),
        const SizedBox(height: 12),
        SizedBox(
          height: h,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: side),
            itemCount: shots.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => _gallery(context, shots, i),
                child: Container(
                  decoration: BoxDecoration(border: Border.all(color: Cc.lineFaint)),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: RommImage(shots[i], placeholder: ColoredBox(color: Cc.raised)),
                  ),
                ),
              ),
            ),
          ),
        ),
      ]);
    }
    for (final MapEntry(key: label, value: games) in x.related.entries) {
      final w = mobile ? 96.0 : 132.0;
      out.addAll([
        const SizedBox(height: 28),
        pad(BlockHeader('$label · ${games.length}')),
        const SizedBox(height: 12),
        SizedBox(
          height: w * 4 / 3 + 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: side),
            itemCount: games.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, i) => MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => openSearch(context, games[i].name),
                child: SizedBox(
                  width: w,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: w, height: w * 4 / 3, child: CoverArt(games[i].coverUrl, title: games[i].name)),
                    const SizedBox(height: 8),
                    Text(games[i].name, maxLines: 2, overflow: TextOverflow.ellipsis, style: CcType.body(11, color: Cc.text)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
    }
    if (x.notes.isNotEmpty) {
      out.addAll([
        const SizedBox(height: 28),
        pad(BlockHeader('Notes · ${x.notes.length}')),
        const SizedBox(height: 12),
        for (final n in x.notes)
          Padding(
            padding: EdgeInsets.fromLTRB(side, 0, side, 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Cc.panel, border: Border.all(color: Cc.lineFaint)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TrackedText([n.author.isEmpty ? 'Your note' : n.author, if (n.title != null) n.title!].join(' · ').toUpperCase(),
                    style: CcType.kicker(9.5, color: Cc.accent)),
                const SizedBox(height: 8),
                SelectableText(n.text, style: CcType.body(mobile ? 12 : 13, color: Cc.text)),
              ]),
            ),
          ),
      ]);
    }
    if (rom.files.length > 1) {
      out.addAll([
        const SizedBox(height: 28),
        pad(BlockHeader('Files · ${rom.files.length}')),
        const SizedBox(height: 10),
        for (final f in rom.files)
          Padding(
            padding: EdgeInsets.fromLTRB(side, 4, side, 4),
            child: Row(children: [
              Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: CcType.body(11.5, color: Cc.text))),
              const SizedBox(width: 12),
              Text(formatBytes(f.size), style: CcType.body(11.5, color: Cc.dim)),
            ]),
          ),
      ]);
    }
    return out;
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  String _date(int epochSec) {
    final d = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000, isUtc: true);
    return '${d.day} ${_months[d.month - 1]} ${d.year}';
  }

  Future<void> _open(String url) async {
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      state._set(() => state._toast = "Couldn't open $url");
    }
  }

  /// Full-window screenshot viewer; arrows, swipe or keys to move, Esc to close.
  void _gallery(BuildContext context, List<String?> shots, int start) {
    ScreenshotGallery.show(context, shots, start);
  }
}

/// Full-window screenshot viewer, shared with the play screen.
class ScreenshotGallery extends StatefulWidget {
  const ScreenshotGallery({super.key, required this.shots, required this.start});

  static Future<void> show(BuildContext context, List<String?> shots, int start) => showDialog<void>(
        context: context,
        barrierColor: const Color(0xF2000000),
        builder: (ctx) => ScreenshotGallery(shots: shots, start: start),
      );

  final List<String?> shots;
  final int start;

  @override
  State<ScreenshotGallery> createState() => _GalleryState();
}

class _GalleryState extends State<ScreenshotGallery> {
  late final _pages = PageController(initialPage: widget.start);
  late int _i = widget.start;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int d) {
    final n = widget.shots.length;
    final next = (_i + d) % n;
    _pages.animateToPage(next < 0 ? next + n : next, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.shots.length;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
      },
      child: Focus(
        autofocus: true,
        child: Stack(children: [
          Positioned.fill(
            child: PageView.builder(
              controller: _pages,
              itemCount: n,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.fromLTRB(80, 70, 80, 70),
                child: InteractiveViewer(
                  child: RommImage(widget.shots[i], fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
                ),
              ),
            ),
          ),
          Positioned(
            top: 24,
            left: 32,
            child: TrackedText('${_i + 1} / $n', style: CcType.kicker(12, color: Cc.dim)),
          ),
          Positioned(
            top: 16,
            right: 24,
            child: CcIconBox(Icons.close, () => Navigator.of(context).pop(), tooltip: 'Close', size: 44),
          ),
          if (n > 1) ...[
            Positioned(
              left: 20,
              top: 0,
              bottom: 0,
              child: Center(child: CcIconBox(Icons.chevron_left, () => _go(-1), tooltip: 'Previous', size: 44)),
            ),
            Positioned(
              right: 20,
              top: 0,
              bottom: 0,
              child: Center(child: CcIconBox(Icons.chevron_right, () => _go(1), tooltip: 'Next', size: 44)),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Five accent stars mapped onto RomM's 0–10 scale (each half star = 1).
class _Stars extends StatelessWidget {
  const _Stars(this.value, this.onChanged);
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          () {
            final full = value >= i * 2;
            final half = !full && value == i * 2 - 1;
            return IconButton(
              tooltip: 'Rate $i',
              visualDensity: VisualDensity.compact,
              icon: Icon(full ? Icons.star : half ? Icons.star_half : Icons.star_border, size: 18, color: Cc.accent),
              onPressed: () => onChanged(full ? i * 2 - 1 : half ? (i - 1) * 2 : i * 2),
            );
          }(),
        if (value > 0) Text('${value / 2}', style: CcType.body(11, color: Cc.dim)),
      ]);
}

class _AchievementRow extends StatelessWidget {
  const _AchievementRow(this.a, this.earnedDate, this.hardcore, {required this.mobile});
  final Achievement a;
  final String? earnedDate;
  final bool hardcore;
  final bool mobile;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final unlocked = earnedDate != null;
    final img = s.client?.resolveAsset(unlocked ? a.badgeUrl : (a.badgeLockedUrl ?? a.badgeUrl));
    final badge = mobile ? 36.0 : 42.0;
    final sub = unlocked
        ? 'Unlocked ${earnedDate!.length > 10 ? earnedDate!.substring(0, 10) : earnedDate}${hardcore ? ' · Hardcore' : ''}'
        : 'Locked${a.description.isEmpty ? '' : ': ${a.description}'}';
    return Plate(
      edge: unlocked,
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        Container(
          width: badge,
          height: badge,
          decoration: BoxDecoration(color: Cc.raised, border: Border.all(color: Cc.fgA(0.12))),
          child: img == null ? null : RommImage(img, grayscale: !unlocked),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TrackedText(a.title.toUpperCase(), style: CcType.label(mobile ? 10.5 : 11.5, color: unlocked ? Cc.fg : Cc.dim)),
            const SizedBox(height: 2),
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: CcType.body(mobile ? 10 : 11, color: Cc.dim)),
          ]),
        ),
        const SizedBox(width: 12),
        TrackedText('${a.points} PTS', style: CcType.label(mobile ? 10 : 11, color: unlocked ? Cc.accent : Cc.faint)),
      ]),
    );
  }
}
