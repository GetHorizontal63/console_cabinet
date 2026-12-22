import 'dart:io';

import 'package:path/path.dart' as p;

/// Keyboard bindings for the play screen's control diagram, read from the
/// emulator's own config so the diagram shows what the keys really do.
///
/// RetroArch is read from retroarch.cfg (next to retroarch.exe in a portable
/// install, else %APPDATA%\RetroArch). Any binding the file doesn't set
/// falls back to RetroArch's built-in keyboard default.
class KeyBindings {
  KeyBindings({
    required this.pad,
    required this.hotkeys,
    required this.source,
    this.controller = const {},
    this.menuCombo,
  });

  /// RetroPad button ('a', 'up', 'l2' …) -> key label; null when unbound.
  final Map<String, String?> pad;

  /// (what it does, key label), bound ones only.
  final List<(String, String)> hotkeys;

  /// Where the bindings came from, for the panel to say.
  final String source;

  /// RetroPad button -> the Xbox-style pad button that presses it.
  final Map<String, String> controller;

  /// RetroArch's own "open its menu" pad combo, when one is set.
  final String? menuCombo;

  /// RetroArch's automatic pad setup goes by position: its B is the bottom
  /// face button (A on an Xbox pad), its A the right one, and so on.
  static const _xboxByPosition = {
    'up': 'D-pad', 'down': 'D-pad', 'left': 'D-pad', 'right': 'D-pad',
    'a': 'B', 'b': 'A', 'x': 'Y', 'y': 'X', 'l': 'LB', 'r': 'RB', 'l2': 'LT', 'r2': 'RT',
    'l3': 'LS', 'r3': 'RS', 'select': 'View', 'start': 'Menu',
  };

  /// input_menu_toggle_gamepad_combo values.
  static const _combos = {
    '1': 'Down + Y + L1 + R1', '2': 'L3 + R3', '3': 'L1 + R1 + Start + Select', '4': 'Start + Select',
    '5': 'L3 + R1', '6': 'L1 + R1',
  };

  static const padButtons = [
    'up', 'down', 'left', 'right', 'a', 'b', 'x', 'y', 'l', 'r', 'l2', 'r2', 'l3', 'r3', 'select', 'start',
  ];

  /// RetroArch's keyboard defaults for player 1 and its hotkeys.
  static const _raPadDefaults = {
    'up': 'up', 'down': 'down', 'left': 'left', 'right': 'right',
    'a': 'x', 'b': 'z', 'x': 's', 'y': 'a', 'l': 'q', 'r': 'w',
    'select': 'rshift', 'start': 'enter',
  };

  static const _raHotkeys = [
    ('menu_toggle', 'Emulator menu', 'f1'),
    ('save_state', 'Save state', 'f2'),
    ('load_state', 'Load state', 'f4'),
    ('state_slot_decrease', 'Previous save slot', 'f6'),
    ('state_slot_increase', 'Next save slot', 'f7'),
    ('toggle_fast_forward', 'Fast forward (toggle)', 'space'),
    ('hold_fast_forward', 'Fast forward (hold)', 'l'),
    ('hold_slowmotion', 'Slow motion (hold)', 'e'),
    ('rewind', 'Rewind (hold, if enabled)', 'r'),
    ('pause_toggle', 'Pause', 'p'),
    ('frame_advance', 'Next frame while paused', 'k'),
    ('reset', 'Reset game', 'h'),
    ('screenshot', 'Screenshot', 'f8'),
    ('exit_emulator', 'Quit the game', 'escape'),
  ];

  static Future<KeyBindings?> forEmulator(String emulatorId, String? exePath) async {
    if (emulatorId != 'retroarch') return null;
    final candidates = [
      if (exePath != null) p.join(p.dirname(exePath), 'retroarch.cfg'),
      if (Platform.environment['APPDATA'] case final appData?) p.join(appData, 'RetroArch', 'retroarch.cfg'),
    ];
    Map<String, String> cfg = const {};
    String source = "RetroArch's default keys";
    for (final path in candidates) {
      final f = File(path);
      if (!await f.exists()) continue;
      try {
        cfg = _parseCfg(await f.readAsString());
        source = 'Keys from ${p.basename(path)} (RetroArch)';
        break;
      } catch (_) {
        // Unreadable: try the next place, else defaults.
      }
    }
    String? bound(String key, String? def) {
      final v = cfg[key] ?? def;
      return (v == null || v.isEmpty || v == 'nul') ? null : keyLabel(v);
    }

    String padFor(String b) {
      // A button number set by hand in retroarch.cfg wins over the position rule.
      final raw = cfg['input_player1_${b}_btn'];
      if (raw != null && raw.isNotEmpty && raw != 'nul') return 'Btn $raw';
      return _xboxByPosition[b]!;
    }

    final combo = cfg['input_menu_toggle_gamepad_combo'];
    return KeyBindings(
      controller: {for (final b in padButtons) b: padFor(b)},
      menuCombo: (combo == null || combo == '0') ? null : (_combos[combo] ?? 'combo $combo'),
      pad: {for (final b in padButtons) b: bound('input_player1_$b', _raPadDefaults[b])},
      hotkeys: [
        for (final (k, what, def) in _raHotkeys)
          if (bound('input_$k', def) case final key?) (what, key),
      ],
      source: source,
    );
  }

  static Map<String, String> _parseCfg(String text) {
    final out = <String, String>{};
    for (final line in text.split('\n')) {
      final m = RegExp(r'^\s*([A-Za-z0-9_]+)\s*=\s*"?([^"\r]*)"?\s*$').firstMatch(line);
      if (m != null) out[m.group(1)!] = m.group(2)!.trim();
    }
    return out;
  }

  static const _names = {
    'up': '↑', 'down': '↓', 'left': '←', 'right': '→', 'enter': 'Enter', 'kp_enter': 'Num Enter',
    'space': 'Space', 'escape': 'Esc', 'tab': 'Tab', 'backspace': 'Bksp', 'rshift': 'R Shift',
    'shift': 'Shift', 'lshift': 'L Shift', 'rctrl': 'R Ctrl', 'ctrl': 'Ctrl', 'lctrl': 'L Ctrl',
    'ralt': 'R Alt', 'alt': 'Alt', 'lalt': 'L Alt', 'insert': 'Ins', 'del': 'Del', 'home': 'Home',
    'end': 'End', 'pageup': 'PgUp', 'pagedown': 'PgDn', 'comma': ',', 'period': '.', 'minus': '-',
    'equals': '=', 'slash': '/', 'backslash': '\\', 'semicolon': ';', 'quote': "'", 'tilde': '`',
    'leftbracket': '[', 'rightbracket': ']', 'capslock': 'Caps',
  };

  /// RetroArch's key names as printed on a keyboard.
  static String keyLabel(String raw) {
    final k = raw.toLowerCase();
    if (_names[k] case final n?) return n;
    if (k.startsWith('kp_')) return 'Num ${keyLabel(k.substring(3))}';
    if (k.startsWith('keypad')) return 'Num ${k.substring(6)}';
    return k.length == 1 ? k.toUpperCase() : k[0].toUpperCase() + k.substring(1);
  }
}
