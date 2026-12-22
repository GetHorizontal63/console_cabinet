import 'dart:io';

import 'package:flutter/material.dart';

import '../../romm/romm_client.dart';
import '../../romm/romm_store.dart';
import '../../ui/cc_widgets.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/shell.dart';
import '../../ui/theme.dart';
import 'storage_setup_screen.dart';

/// Sign in to the user's own RomM server. Pops with true on success.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _url = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _token = TextEditingController();
  AuthMode _mode = AuthMode.password;
  bool _trust = false;
  bool _showPass = false;
  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_url.text.isEmpty && _user.text.isEmpty) {
      final store = context.romm.store;
      _url.text = store.lastUrl;
      _user.text = store.savedUsername;
      _mode = store.savedAuthMode;
      _trust = store.savedTrust;
    }
  }

  @override
  void dispose() {
    for (final c in [_url, _user, _pass, _token]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _connect() async {
    final session = context.romm;
    final cfg = RommConfig(
      baseUrl: RommConfig.normalizeUrl(_url.text),
      authMode: _mode,
      username: _user.text.trim(),
      password: _pass.text,
      token: _token.text.trim(),
      trustSelfSigned: _trust,
    );
    if (cfg.baseUrl.isEmpty) {
      setState(() => _error = 'Enter your RomM server address');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final client = RommClient(cfg);
    try {
      try {
        await client.heartbeat();
      } on RommException {
        rethrow;
      } catch (e) {
        throw StateError("Can't reach RomM at ${cfg.baseUrl} ($e)");
      }
      final me = await client.me();
      await session.store.save(cfg);
      session.use(client);
      session.setUser(me);
      try {
        await session.refreshSession();
      } catch (_) {}
      await session.rescan();
      if (!mounted) return;
      if (!session.store.hasRomsRoot) await push<bool>(context, const StorageSetupScreen());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Signed in as ${me.username}')));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!identical(session.client, client)) client.close();
      if (mounted) setState(() => _error = e is RommException ? e.message : '$e'.replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _signIn({required bool mobile}) => ListenableBuilder(
        listenable: _url,
        builder: (_, _) => CcButton(
          _busy ? 'Connecting…' : 'Sign in',
          _busy || _url.text.trim().isEmpty ? null : _connect,
          kind: CcButtonKind.inverse,
          height: mobile ? 46 : 44,
          fontSize: mobile ? 10.5 : 11,
          expand: mobile,
        ),
      );

  List<Widget> _form({required bool mobile}) {
    void submit(String _) {
      if (!_busy) _connect();
    }

    final user = CcField('Username', _user, action: TextInputAction.next);
    final pass = CcField(
      'Password',
      _pass,
      obscure: !_showPass,
      action: TextInputAction.done,
      onSubmitted: submit,
      suffix: IconButton(
        tooltip: _showPass ? 'Hide password' : 'Show password',
        icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility, size: 18),
        onPressed: () => setState(() => _showPass = !_showPass),
      ),
    );
    final keystore = Platform.isAndroid ? 'Android keystore' : 'system keystore';
    return [
      CcField('Server address', _url,
          hint: '192.168.1.20:8080 or https://romm.example.com',
          keyboardType: TextInputType.url,
          action: TextInputAction.next),
      SizedBox(height: mobile ? 14 : 20),
      UnderlineTabs<AuthMode>(
        size: mobile ? 10.5 : 11,
        items: [
          TabItem(AuthMode.password, mobile ? 'Password' : 'Username & password'),
          const TabItem(AuthMode.token, 'API token'),
        ],
        selected: _mode,
        onSelected: (m) => setState(() => _mode = m),
      ),
      SizedBox(height: mobile ? 14 : 16),
      if (_mode == AuthMode.password && mobile) ...[user, const SizedBox(height: 12), pass],
      if (_mode == AuthMode.password && !mobile)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: user),
          const SizedBox(width: 12),
          Expanded(child: pass),
        ]),
      if (_mode == AuthMode.token)
        CcField('API token', _token,
            obscure: true, hint: 'Create one in RomM → Profile → Client tokens', onSubmitted: submit),
      SizedBox(height: mobile ? 16 : 18),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TrackedText(mobile ? 'ALLOW SELF-SIGNED CERTIFICATE' : 'ALLOW A SELF-SIGNED CERTIFICATE',
                style: CcType.label(mobile ? 10.5 : 11, color: Cc.fg)),
            const SizedBox(height: 2),
            Text(mobile ? 'Only for this server' : 'Only for this server, for HTTPS on your own network',
                style: CcType.body(mobile ? 10.5 : 11, color: Cc.mute)),
          ]),
        ),
        CcToggle(_trust, (v) => setState(() => _trust = v), label: 'Allow a self-signed certificate'),
      ]),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: CcType.body(12, color: Cc.error)),
      ],
      SizedBox(height: mobile ? 12 : 26),
      if (mobile)
        Text('Your password or token is stored in the $keystore.', style: CcType.body(10.5, color: Cc.faint))
      else
        Row(children: [
          _signIn(mobile: false),
          const SizedBox(width: 16),
          Expanded(
            child: Text('Your password or token is stored in the $keystore.', style: CcType.body(11, color: Cc.faint)),
          ),
        ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final active = context.romm.connected ? ShellTab.profile : null;
    if (wide) {
      final w = DesktopWidth.widthFor(MediaQuery.sizeOf(context).width); // the content column, not the window
      final panelLeft = (w * 0.18).clamp(40.0, 360.0).toDouble();
      final formLeft = (w * 0.444) < panelLeft + 280 ? panelLeft + 280 : w * 0.444;
      return PushedFrame(
        active: active,
        child: Stack(children: [
          Positioned.fill(child: GuideLines(xs: const [0.444, 0.82], ys: const [250])),
          Positioned(
            left: panelLeft,
            top: 0,
            bottom: 0,
            width: 220,
            child: const PortraitColumn(child: Center(child: _ServerGlyph(size: 96))),
          ),
          Positioned(left: w * 0.83, top: 236, child: const CodeLabel('RomM 3.x – 5.x ▾')),
          Positioned.fill(
            left: formLeft,
            child: ListView(padding: const EdgeInsets.fromLTRB(0, 160, 40, 100), children: [
              Align(alignment: Alignment.topLeft, child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 500),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TrackedText('CONNECT TO YOUR', style: CcType.kicker(13, color: Cc.fg)),
                  const SizedBox(height: 8),
                  Row(children: [
                    Flexible(child: TrackedText('ROMM SERVER', style: CcType.display(50))),
                    const SizedBox(width: 14),
                    const TargetDot(),
                  ]),
                  const SizedBox(height: 18),
                  Text(
                    'Sign in by IP address or URL to browse your own library and download games into ES-DE style folders.',
                    style: CcType.body(12.5, color: Cc.dim),
                  ),
                  const SizedBox(height: 26),
                  ..._form(mobile: false),
                ]),
              )),
            ]),
          ),
        ]),
      );
    }

    final top = MediaQuery.paddingOf(context).top;
    return PushedFrame(
      active: active,
      action: _signIn(mobile: true),
      child: ListView(
        padding: EdgeInsets.only(bottom: PushedFrame.mobileBottom + MediaQuery.paddingOf(context).bottom),
        children: [
          SizedBox(height: top + 190, child: const PortraitColumn(child: Center(child: _ServerGlyph(size: 60)))),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TrackedText('CONNECT TO YOUR', style: CcType.kicker(10, color: Cc.fg)),
              const SizedBox(height: 6),
              Row(children: [
                Flexible(child: TrackedText('ROMM SERVER', style: CcType.display(30))),
                const SizedBox(width: 10),
                const TargetDot(size: 12),
              ]),
              const SizedBox(height: 20),
              ..._form(mobile: true),
            ]),
          ),
        ],
      ),
    );
  }
}

/// Three stacked server units, the top one lit.
class _ServerGlyph extends StatelessWidget {
  const _ServerGlyph({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size * 1.25), painter: _ServerPainter(Cc.onAccent, Cc.accent));
}

class _ServerPainter extends CustomPainter {
  _ServerPainter(this.fg, this.accent);
  final Color fg;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 96);
    final p = Paint()
      ..color = fg
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final y in [4.0, 45.0, 86.0]) {
      canvas.drawRect(Rect.fromLTWH(4, y, 88, 30), p);
      canvas.drawLine(Offset(16, y + 15), Offset(46, y + 15), p);
    }
    canvas.drawCircle(const Offset(78, 19), 3, Paint()..color = accent);
    canvas.drawCircle(const Offset(78, 60), 3, Paint()..color = fg);
    canvas.drawCircle(const Offset(78, 101), 3, Paint()..color = fg);
  }

  @override
  bool shouldRepaint(_ServerPainter old) => old.fg != fg || old.accent != accent;
}
