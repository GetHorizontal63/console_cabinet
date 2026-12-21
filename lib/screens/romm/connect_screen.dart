import 'package:flutter/material.dart';

import '../../romm/romm_client.dart';
import '../../romm/romm_store.dart';
import '../../ui/romm_actions.dart';
import '../../ui/romm_widgets.dart';
import '../../ui/theme.dart';
import 'storage_setup_screen.dart';

/// Sign in to the user's own RomM server. Pops with true on success.
/// Ported from romm_to_esde_downloader's ConnectScreen.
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    InputDecoration deco(String label, IconData icon, [String? hint]) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          hintText: hint,
          hintStyle: const TextStyle(color: Xb.textFaint),
        );
    return Scaffold(
      appBar: AppBar(),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Xb.green.withValues(alpha: 0.30), Colors.transparent],
          ),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.all(24), children: [
              Container(
                width: 56,
                height: 56,
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: Xb.green, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.dns, color: Colors.white, size: 30),
                ),
              ),
              const SizedBox(height: 14),
              Text('Sign in to RomM', style: t.headlineLarge),
              const SizedBox(height: 8),
              Text('Connect to your own RomM server by IP address or URL to browse and download your library.',
                  style: t.bodyMedium?.copyWith(color: Xb.textDim)),
              const SizedBox(height: 18),
              TextField(
                controller: _url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: deco('Server address', Icons.dns, '192.168.1.20:8080 or https://romm.example.com'),
              ),
              const SizedBox(height: 14),
              SegmentedButton<AuthMode>(
                segments: const [
                  ButtonSegment(value: AuthMode.password, label: Text('Username & password')),
                  ButtonSegment(value: AuthMode.token, label: Text('API token')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              const SizedBox(height: 14),
              if (_mode == AuthMode.password) ...[
                TextField(
                  controller: _user,
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  decoration: deco('Username', Icons.person),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _pass,
                  obscureText: !_showPass,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _busy ? null : _connect(),
                  decoration: deco('Password', Icons.lock).copyWith(
                    suffixIcon: IconButton(
                      tooltip: _showPass ? 'Hide password' : 'Show password',
                      icon: Icon(_showPass ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _showPass = !_showPass),
                    ),
                  ),
                ),
              ] else
                TextField(
                  controller: _token,
                  obscureText: true,
                  autocorrect: false,
                  onSubmitted: (_) => _busy ? null : _connect(),
                  decoration: deco('API token', Icons.key, 'Create one in RomM → Profile → Client tokens'),
                ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Allow a self-signed certificate', style: t.titleSmall),
                    Text('Only for this server, for HTTPS on your own network',
                        style: t.bodySmall?.copyWith(color: Xb.textDim)),
                  ]),
                ),
                Switch(value: _trust, onChanged: (v) => setState(() => _trust = v)),
              ]),
              const SizedBox(height: 8),
              Text('Your password or token is stored in the system keystore.',
                  style: t.bodySmall?.copyWith(color: Xb.textFaint)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: t.bodyMedium?.copyWith(color: Xb.error)),
              ],
              const SizedBox(height: 16),
              ListenableBuilder(
                listenable: _url,
                builder: (_, __) => XbButton(
                  _busy ? 'Connecting…' : 'Sign in',
                  _busy || _url.text.trim().isEmpty ? null : _connect,
                  expand: true,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
