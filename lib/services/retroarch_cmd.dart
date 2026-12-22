import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// RetroArch's network commands: short UDP messages to a port on this
/// machine. Games started from Console Cabinet turn the port on (see
/// GameLauncher's docked settings), so the in-game menu can pause, save and
/// load states, and reset without touching RetroArch's own menu.
class RetroArchCmd {
  RetroArchCmd._();

  static const port = 55355;

  static Future<void> send(String command) async {
    final sock = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    try {
      sock.send(utf8.encode(command), InternetAddress.loopbackIPv4, port);
    } finally {
      sock.close();
    }
  }

  /// True when RetroArch says the game is paused, false when playing, null
  /// when it doesn't answer (older RetroArch, or the port is off).
  static Future<bool?> paused() async {
    final sock = await RawDatagramSocket.bind(InternetAddress.loopbackIPv4, 0);
    final reply = Completer<String?>();
    final sub = sock.listen((e) {
      if (e != RawSocketEvent.read) return;
      final d = sock.receive();
      if (d != null && !reply.isCompleted) reply.complete(utf8.decode(d.data, allowMalformed: true));
    });
    try {
      sock.send(utf8.encode('GET_STATUS'), InternetAddress.loopbackIPv4, port);
      final text = await reply.future.timeout(const Duration(milliseconds: 600), onTimeout: () => null);
      if (text == null) return null;
      // "GET_STATUS PAUSED snes,Title,crc32=…" or "GET_STATUS PLAYING …".
      if (text.contains('PAUSED')) return true;
      if (text.contains('PLAYING')) return false;
      return null;
    } finally {
      await sub.cancel();
      sock.close();
    }
  }

  static Future<void> pauseToggle() => send('PAUSE_TOGGLE');
  static Future<void> saveState() => send('SAVE_STATE');
  static Future<void> loadState() => send('LOAD_STATE');
  static Future<void> reset() => send('RESET');
}
