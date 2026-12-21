import 'package:flutter/material.dart';

import '../../models/catalog.dart';
import '../../romm/game_keys.dart';
import '../../romm/romm_models.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';

/// One game: versions, download / delete, RomM tracking, RetroAchievements,
/// summary, screenshots and files, on a backdrop coloured by the cover art.
/// Ported from romm_to_esde_downloader's GameScreen.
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
  RomUserProps? _props;
  int? _propsFor;
  GamePalette? _pal;
  String? _palFor;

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

  /// setState for the section builders in [_GameView].
  void _set(VoidCallback f) {
    if (mounted) setState(f);
  }

  void _loadPalette(String? cover, String? maker) {
    if (_palFor == cover && _pal != null) return;
    _palFor = cover;
    _pal = GamePalette.forMaker(maker);
    paletteFor(context.romm, cover, maker).then((p) {
      if (mounted && _palFor == cover) setState(() => _pal = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    return RommBuilder(builder: (context) {
      final r = _details[_selectedId];
      if (r == null) {
        return Scaffold(
          appBar: AppBar(),
          body: _error != null
              ? EmptyState(_error!, action: 'Back', onAction: () => Navigator.of(context).pop())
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
      final cover = s.coverFor(r);
      _loadPalette(cover, console?.maker);
      final pal = _pal!;
      final own = s.ownership([r, ...versions.where((v) => v.id != r.id)], console?.id);
      final wide = isWide(context);
      final view = _GameView(
        state: this,
        rom: r,
        versions: versions,
        console: console,
        cover: cover,
        pal: pal,
        own: own,
        props: _props ?? r.user,
      );

      final backdrop = Stack(fit: StackFit.expand, children: [
        GlassBackground(palette: pal),
        BlurredArt(cover, sigma: 30, opacity: 0.6),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: wide ? Alignment.centerRight : Alignment.topCenter,
              end: wide ? Alignment.centerLeft : Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.10),
                Colors.black.withValues(alpha: 0.45),
                Colors.black.withValues(alpha: 0.78),
              ],
            ),
          ),
        ),
      ]);

      final Widget content;
      if (wide) {
        // Console-style game hub: info and actions left, details right.
        content = SafeArea(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              flex: 44,
              child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                const Align(alignment: Alignment.centerLeft, child: BackButton()),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: view.titleBlock(context, true)),
                ...view.actions(context),
                ...view.versionPicker(context),
              ]),
            ),
            Expanded(
              flex: 56,
              child: ListView(padding: const EdgeInsets.fromLTRB(0, 8, 8, 24), children: [
                ...view.tracking(context),
                ...view.achievements(context),
                ...view.about(context),
              ]),
            ),
          ]),
        );
      } else {
        content = ListView(padding: const EdgeInsets.only(bottom: 32), children: [
          SafeArea(
            bottom: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const BackButton(),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: view.titleBlock(context, false)),
            ]),
          ),
          ...view.actions(context),
          ...view.versionPicker(context),
          ...view.tracking(context),
          ...view.achievements(context),
          ...view.about(context),
        ]);
      }

      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: pal.primary, onPrimary: pal.onPrimary),
          chipTheme: Theme.of(context).chipTheme.copyWith(
                selectedColor: pal.primary.withValues(alpha: 0.85),
                secondaryLabelStyle: TextStyle(color: pal.onPrimary),
                checkmarkColor: pal.onPrimary,
              ),
          sliderTheme: SliderThemeData(
            thumbColor: pal.primary,
            activeTrackColor: pal.primary.withValues(alpha: 0.75),
            inactiveTrackColor: Xb.surfaceTop,
          ),
          textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: pal.primary)),
        ),
        child: Scaffold(body: Stack(fit: StackFit.expand, children: [backdrop, content])),
      );
    });
  }
}

/// The sections of the game page, shared by the narrow and wide layouts.
class _GameView {
  _GameView({
    required this.state,
    required this.rom,
    required this.versions,
    required this.console,
    required this.cover,
    required this.pal,
    required this.own,
    required this.props,
  });

  final _GameScreenState state;
  final Rom rom;
  final List<Rom> versions;
  final Console? console;
  final String? cover;
  final GamePalette pal;
  final Ownership own;
  final RomUserProps props;

  void _update(Map<String, Object?> change, RomUserProps local, {bool lastPlayed = false}) =>
      state._update(rom, change, local, lastPlayed: lastPlayed);

  Widget _header(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
        child: Text(t, style: Theme.of(context).textTheme.titleLarge),
      );

  Widget _label(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Xb.textDim)),
      );

  Widget titleBlock(BuildContext context, bool compact) {
    final t = Theme.of(context).textTheme;
    // Long names step down a size so the title block stays compact next to the cover.
    final titleStyle = rom.name.length > 60
        ? t.titleMedium
        : (compact || rom.name.length > 24)
            ? t.titleLarge
            : t.headlineMedium;
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      SizedBox(
        width: compact ? 104 : 128,
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(borderRadius: tileRadius, child: Cover(cover, rom.name, pal.primary)),
        ),
      ),
      const SizedBox(width: 16),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            if (console != null) ...[ConsoleIcon(console!, size: 20), const SizedBox(width: 6)],
            Flexible(
              child: Text(rom.platformName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelMedium?.copyWith(color: Xb.textDim)),
            ),
          ]),
          Text(rom.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: titleStyle),
          const SizedBox(height: 4),
          Text([if (rom.releaseYear != null) '${rom.releaseYear}', ...rom.developers.take(1)].join(' · '),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: Xb.textDim)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(formatBytes(rom.sizeBytes)),
            for (final reg in rom.regions.take(2)) Pill(reg),
            if (own.exact) Pill('On device', color: pal.primary, textColor: pal.onPrimary),
          ]),
        ]),
      ),
    ]);
  }

  List<Widget> actions(BuildContext context) {
    final s = context.romm;
    final q = context.downloads;
    final job = q.activeFor(rom.id);
    final t = Theme.of(context).textTheme;
    final c = console;
    Widget main;
    if (c == null) {
      main = const Text("This console isn't one of the supported download targets.", style: TextStyle(color: Xb.gold));
    } else if (job != null) {
      main = Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(job.total > 0 ? '${job.phase} · ${formatBytes(job.done)} of ${formatBytes(job.total)}' : job.phase,
                style: t.labelLarge),
            const SizedBox(height: 6),
            ProgressBar(job.progress, color: pal.primary),
          ]),
        ),
        IconButton(tooltip: 'Cancel', icon: const Icon(Icons.close), onPressed: () => q.cancel(rom.id)),
      ]);
    } else if (own.exact) {
      main = Row(children: [
        const Expanded(child: XbSecondaryButton('Installed', null, icon: Icons.check_circle)),
        const SizedBox(width: 10),
        XbSecondaryButton('Re-download', () => downloadRom(context, rom, c.id), icon: Icons.refresh),
        if (s.store.installedFor(rom.id) != null)
          IconButton(
            tooltip: 'Delete from device',
            icon: const Icon(Icons.delete, color: Xb.textDim),
            onPressed: () => _confirmDelete(context),
          ),
      ]);
    } else {
      main = XbButton(
        versions.length > 1 ? 'Download this version' : 'Download',
        () => downloadRom(context, rom, c.id),
        icon: Icons.download,
        color: pal.primary,
        contentColor: pal.onPrimary,
        expand: true,
      );
    }
    final toast = state._toast;
    return [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          main,
          // Cross-console and other-version ownership hints.
          if (!own.exact && own.here) ...[
            const SizedBox(height: 10),
            const _Note('Another version of this game is already on this device.'),
          ],
          if (own.elsewhere.isNotEmpty) ...[
            const SizedBox(height: 10),
            _Note('Already on this device for '
                '${own.elsewhere.map((id) => s.consoleById(id)?.shortName ?? id).join(', ')}.'),
          ],
          if (c != null) ...[
            const SizedBox(height: 10),
            Text('Saves to ${s.folderFor(c)}${s.unzipFor(c) ? ' · unzips archives' : ''}',
                style: t.bodySmall?.copyWith(color: Xb.textFaint)),
          ],
          const SizedBox(height: 10),
          XbSecondaryButton('Mark as played now', () {
            _update({'now_playing': true}, props.copyWith(nowPlaying: true), lastPlayed: true);
            state._set(() => state._toast = 'Marked as played');
          }, icon: Icons.play_arrow, expand: true),
          if (toast != null) ...[
            const SizedBox(height: 10),
            Text(toast,
                style: t.bodySmall?.copyWith(color: toast.startsWith("Couldn't") ? Xb.error : pal.primary)),
          ],
        ]),
      ),
    ];
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final q = context.downloads;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete from device?'),
        content: Text("Removes the files this app downloaded for ${rom.name}. Your RomM library isn't affected."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: Xb.textDim))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete', style: TextStyle(color: Xb.error))),
        ],
      ),
    );
    if (ok != true) return;
    final done = await q.deleteLocal(rom.id);
    if (!done) state._set(() => state._toast = "Couldn't delete every file");
  }

  List<Widget> versionPicker(BuildContext context) {
    if (versions.length <= 1) return const [];
    final s = context.romm;
    final names = s.index.namesIn(console?.id);
    final t = Theme.of(context).textTheme;
    return [
      _header(context, 'Versions (${versions.length})'),
      for (final v in versions)
        Glass(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
          padding: const EdgeInsets.all(12),
          strength: v.id == rom.id ? 1.8 : 1,
          selected: v.id == rom.id,
          onTap: () => state._set(() => state._selectedId = v.id),
          child: Row(children: [
            Icon(v.id == rom.id ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: v.id == rom.id ? Colors.white : Xb.textFaint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(v.fsName, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                Text(
                  [
                    if (v.regions.isNotEmpty) v.regions.join(', '),
                    formatBytes(v.sizeBytes),
                    if (v.multiFile) '${v.files.length} files',
                  ].join(' · '),
                  style: t.labelSmall?.copyWith(color: Xb.textDim),
                ),
              ]),
            ),
            if (s.store.isInstalled(v, names)) StatusTag('ON DEVICE', color: pal.primary),
          ]),
        ),
    ];
  }

  List<Widget> tracking(BuildContext context) {
    return [
      _header(context, 'Game tracking'),
      Glass(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilterChip(
              label: const Text('Now playing'),
              selected: props.nowPlaying,
              onSelected: (_) =>
                  _update({'now_playing': !props.nowPlaying}, props.copyWith(nowPlaying: !props.nowPlaying)),
            ),
            FilterChip(
              avatar: Icon(props.backlogged ? Icons.bookmark : Icons.bookmark_border, size: 18),
              showCheckmark: false,
              label: const Text('Backlog'),
              selected: props.backlogged,
              onSelected: (_) =>
                  _update({'backlogged': !props.backlogged}, props.copyWith(backlogged: !props.backlogged)),
            ),
          ]),
          const SizedBox(height: 14),
          _label(context, 'Status'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final st in PlayStatus.values)
              ChoiceChip(
                label: Text(st.label),
                selected: props.status == st,
                onSelected: (_) {
                  final next = props.status == st ? null : st;
                  _update({'status': next?.api}, props.copyWith(status: () => next));
                },
              ),
          ]),
          const SizedBox(height: 14),
          _label(context, 'Your rating'),
          _StarRating(props.rating, (v) => _update({'rating': v}, props.copyWith(rating: v))),
          const SizedBox(height: 14),
          _CommitSlider('Difficulty', props.difficulty, 10, (v) => '$v / 10',
              (v) => _update({'difficulty': v}, props.copyWith(difficulty: v))),
          _CommitSlider('Completion', props.completion, 100, (v) => '$v%',
              (v) => _update({'completion': v}, props.copyWith(completion: v))),
        ]),
      ),
    ];
  }

  List<Widget> achievements(BuildContext context) {
    final s = context.romm;
    final user = s.user;
    final progress = user?.raProgress.where((p) => p.romRaId != null && p.romRaId == rom.raId).firstOrNull;
    final t = Theme.of(context).textTheme;
    final out = <Widget>[
      Row(children: [
        Expanded(child: _header(context, 'Achievements')),
        if (user?.raUsername != null && rom.raId != null)
          Padding(
            padding: const EdgeInsets.only(right: 8, top: 12),
            child: TextButton.icon(
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(state._syncing ? 'Syncing…' : 'Sync'),
              onPressed: state._syncing
                  ? null
                  : () async {
                      state._set(() => state._syncing = true);
                      try {
                        await s.client!.refreshAchievements(user!.id);
                        s.setUser(await s.client!.me());
                      } catch (e) {
                        state._set(() => state._toast = "Couldn't sync achievements: $e");
                      }
                      state._set(() => state._syncing = false);
                    },
            ),
          ),
      ]),
    ];
    if (rom.achievements.isEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text(
          rom.raId == null
              ? "RomM hasn't matched this game to RetroAchievements."
              : 'No achievements listed for this game.',
          style: const TextStyle(color: Xb.textDim),
        ),
      ));
      return out;
    }
    final earnedList = rom.achievements.where((a) => progress?.earned.containsKey(a.badgeId) == true).toList();
    final pts = earnedList.fold<int>(0, (a, x) => a + x.points);
    final allPts = rom.achievements.fold<int>(0, (a, x) => a + x.points);
    final n = rom.achievements.length;
    out.add(Glass(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${earnedList.length} of $n unlocked', style: t.titleMedium),
              Text('$pts / $allPts points', style: t.bodySmall?.copyWith(color: Xb.textDim)),
            ]),
          ),
          Text('${earnedList.length * 100 ~/ n}%', style: t.titleLarge?.copyWith(color: pal.primary)),
        ]),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: earnedList.length / n,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
          color: pal.primary,
          backgroundColor: Xb.surfaceTop,
        ),
        if (user?.raUsername == null) ...[
          const SizedBox(height: 10),
          Text('Link your RetroAchievements username in Profile to track unlocks.',
              style: t.bodySmall?.copyWith(color: Xb.gold)),
        ],
      ]),
    ));
    for (final a in rom.achievements) {
      out.add(_AchievementRow(a, progress?.earned[a.badgeId], progress?.hardcore.contains(a.badgeId) == true, pal));
    }
    return out;
  }

  List<Widget> about(BuildContext context) {
    final s = context.romm;
    final t = Theme.of(context).textTheme;
    final summary = rom.summary;
    return [
      if ((summary != null && summary.trim().isNotEmpty) || rom.genres.isNotEmpty) ...[
        _header(context, 'About'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (rom.genres.isNotEmpty) ...[
              Wrap(spacing: 6, runSpacing: 6, children: [for (final g in rom.genres) Pill(g)]),
              const SizedBox(height: 10),
            ],
            if (summary != null) Text(summary, style: t.bodyMedium?.copyWith(color: Xb.textDim)),
          ]),
        ),
      ],
      if (rom.screenshots.isNotEmpty) ...[
        _header(context, 'Screenshots'),
        SizedBox(
          height: 140,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: rom.screenshots.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => ClipRRect(
              borderRadius: tileRadius,
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: RommImage(s.client?.resolveAsset(rom.screenshots[i]),
                    placeholder: Container(color: Xb.surfaceHi)),
              ),
            ),
          ),
        ),
      ],
      if (rom.files.length > 1) ...[
        _header(context, 'Files (${rom.files.length})'),
        for (final f in rom.files)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(children: [
              Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall)),
              Text(formatBytes(f.size), style: t.bodySmall?.copyWith(color: Xb.textDim)),
            ]),
          ),
      ],
    ];
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Glass(
        padding: const EdgeInsets.all(10),
        child: SizedBox(width: double.infinity, child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
      );
}

/// Five stars mapped onto RomM's 0–10 scale (each half star = 1).
class _StarRating extends StatelessWidget {
  const _StarRating(this.value, this.onChanged);
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 1; i <= 5; i++)
          () {
            final full = value >= i * 2;
            final half = !full && value == i * 2 - 1;
            return IconButton(
              tooltip: 'Rate $i',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                full
                    ? Icons.star
                    : half
                        ? Icons.star_half
                        : Icons.star_border,
                color: Xb.gold,
              ),
              onPressed: () => onChanged(full
                  ? i * 2 - 1
                  : half
                      ? (i - 1) * 2
                      : i * 2),
            );
          }(),
        if (value > 0)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text('${value / 2}', style: const TextStyle(color: Xb.textDim)),
          ),
      ]);
}

/// Slider that only calls the server once the thumb is released.
class _CommitSlider extends StatefulWidget {
  const _CommitSlider(this.label, this.value, this.max, this.format, this.onCommit);
  final String label;
  final int value;
  final int max;
  final String Function(int) format;
  final ValueChanged<int> onCommit;

  @override
  State<_CommitSlider> createState() => _CommitSliderState();
}

class _CommitSliderState extends State<_CommitSlider> {
  late double _local = widget.value.toDouble();

  @override
  void didUpdateWidget(_CommitSlider old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _local = widget.value.toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(widget.label, style: t.labelLarge?.copyWith(color: Xb.textDim)),
        const Spacer(),
        Text(widget.format(_local.round()), style: t.labelLarge),
      ]),
      Slider(
        value: _local,
        max: widget.max.toDouble(),
        divisions: widget.max <= 10 ? widget.max : null,
        onChanged: (v) => setState(() => _local = v),
        onChangeEnd: (v) {
          if (v.round() != widget.value) widget.onCommit(v.round());
        },
      ),
    ]);
  }
}

class _AchievementRow extends StatelessWidget {
  const _AchievementRow(this.a, this.earnedDate, this.hardcore, this.pal);
  final Achievement a;
  final String? earnedDate;
  final bool hardcore;
  final GamePalette pal;

  @override
  Widget build(BuildContext context) {
    final s = context.romm;
    final unlocked = earnedDate != null;
    final img = s.client?.resolveAsset(unlocked ? a.badgeUrl : (a.badgeLockedUrl ?? a.badgeUrl));
    final t = Theme.of(context).textTheme;
    return Glass(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        SizedBox.square(
          dimension: 52,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Stack(fit: StackFit.expand, children: [
              Container(color: Xb.surfaceTop),
              if (img != null) RommImage(img, grayscale: !unlocked),
              if (!unlocked)
                const Align(
                  alignment: Alignment.bottomRight,
                  child: Padding(padding: EdgeInsets.all(2), child: Icon(Icons.lock, size: 16, color: Xb.textDim)),
                ),
            ]),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: t.titleSmall?.copyWith(color: unlocked ? Xb.text : Xb.textDim)),
            Text(a.description,
                maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: Xb.textDim)),
            if (unlocked)
              Text(
                'Unlocked ${earnedDate!.length > 10 ? earnedDate!.substring(0, 10) : earnedDate}'
                '${hardcore ? ' · Hardcore' : ''}',
                style: t.labelSmall?.copyWith(color: pal.primary),
              ),
          ]),
        ),
        const SizedBox(width: 12),
        Text('${a.points} pts',
            style: t.labelMedium?.copyWith(
                fontWeight: FontWeight.bold, color: unlocked ? pal.primary : Xb.textFaint)),
      ]),
    );
  }
}
