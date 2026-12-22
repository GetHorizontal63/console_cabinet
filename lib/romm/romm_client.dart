import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'romm_models.dart';
import 'romm_store.dart';

class RommException implements Exception {
  RommException(this.code, this.message);
  final int code;
  final String message;
  @override
  String toString() => message;
}

/// Thin client for the RomM REST API (RomM 3.x to 5.x response shapes).
/// Ported from romm_to_esde_downloader's RommApi.kt. Credentials are sent
/// only to the configured server.
class RommClient {
  RommClient(this.config) : base = Uri.parse(config.baseUrl) {
    final io = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..idleTimeout = const Duration(seconds: 30);
    if (config.trustSelfSigned) {
      // Only for the user's own server, never for other hosts.
      io.badCertificateCallback = (cert, host, port) => host == base.host;
    }
    httpClient = IOClient(io);
  }

  final RommConfig config;
  final Uri base;

  /// Shared with the image cache so covers honour the same certificate rules.
  late final http.Client httpClient;

  void close() => httpClient.close();

  Map<String, String> get authHeaders {
    switch (config.authMode) {
      case AuthMode.password:
        if (config.username.isEmpty) return const {};
        final b = base64Encode(utf8.encode('${config.username}:${config.password}'));
        return {'Authorization': 'Basic $b'};
      case AuthMode.token:
        return config.token.isEmpty ? const {} : {'Authorization': 'Bearer ${config.token}'};
    }
  }

  /// Headers for an asset URL: auth only when it is on our own server
  /// (cover art may be hosted elsewhere).
  Map<String, String> headersFor(String url) =>
      Uri.tryParse(url)?.host == base.host ? authHeaders : const {};

  Uri url(List<String> segments, [Map<String, Object?>? query]) {
    final q = <String, dynamic>{};
    query?.forEach((k, v) {
      if (v == null) return;
      q[k] = v is Iterable ? v.map((e) => '$e').toList() : '$v';
    });
    return base.replace(
      pathSegments: [...base.pathSegments.where((s) => s.isNotEmpty), ...segments],
      queryParameters: q.isEmpty ? null : q,
    );
  }

  /// Turns a RomM resource path or absolute URL into a loadable URL.
  String? resolveAsset(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.trim().isEmpty) return null;
    if (pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://')) return pathOrUrl;
    final rel = pathOrUrl.replaceFirst(RegExp(r'^/+'), '');
    // Newer RomM returns paths relative to the resources dir; older ones include /assets/romm/resources.
    final full = rel.startsWith('assets/') ? rel : 'assets/romm/resources/$rel';
    return '${config.baseUrl}/$full';
  }

  Future<Object?> _call(http.BaseRequest req) async {
    req.headers.addAll({...authHeaders, 'Accept': 'application/json'});
    final res = await http.Response.fromStream(await httpClient.send(req).timeout(const Duration(seconds: 60)));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw RommException(res.statusCode, _errorText(res.statusCode, res.body));
    }
    return res.body.trim().isEmpty ? const <String, dynamic>{} : jsonDecode(res.body);
  }

  Future<Object?> _get(List<String> segments, [Map<String, Object?>? query]) =>
      _call(http.Request('GET', url(segments, query)));

  static String _errorText(int code, String body) {
    String? detail;
    try {
      final j = jsonDecode(body);
      if (j is Map && j['detail'] is String) detail = j['detail'] as String;
    } catch (_) {}
    return switch (code) {
      401 => 'Invalid credentials${detail != null ? ' ($detail)' : ''}',
      403 => 'Permission denied${detail != null ? ' ($detail)' : ''}',
      404 => detail ?? 'Not found',
      _ => 'Server error $code${detail != null ? ': $detail' : ''}',
    };
  }

  // ------------------------------------------------------------------ endpoints

  /// The server's version, or throws when it isn't a RomM instance.
  Future<String> heartbeat() async => heartbeatVersion(await _get(['api', 'heartbeat'])) ?? 'unknown';

  Future<RommUser> me() async {
    final o = await _get(['api', 'users', 'me']);
    if (o is! Map || o['id'] == null) {
      throw RommException(401, 'Not signed in. Check your credentials.');
    }
    return RommUser.parse(o.cast<String, dynamic>());
  }

  Future<List<RommPlatform>> platforms() async {
    final body = await _get(['api', 'platforms']);
    return body is List
        ? body.whereType<Map>().map((m) => RommPlatform.parse(m.cast<String, dynamic>())).toList()
        : const [];
  }

  /// [orderBy] empty leaves ordering to the server.
  /// [platformIds] reads several platforms at once (a console whose games
  /// sit in more than one RomM folder); RomM 3.x only takes the first.
  Future<RomPage> roms({
    int? platformId,
    List<int>? platformIds,
    String? search,
    int offset = 0,
    int limit = 60,
    String orderBy = 'name',
    String orderDir = 'asc',
    Map<String, Object?> extra = const {},
  }) async {
    final body = await _get(['api', 'roms'], {
      'platform_ids': platformIds ?? platformId, // RomM 4+
      'platform_id': platformIds?.firstOrNull ?? platformId, // RomM 3.x
      'search_term': (search == null || search.trim().isEmpty) ? null : search.trim(),
      'offset': offset,
      'limit': limit,
      if (orderBy.isNotEmpty) 'order_by': orderBy,
      if (orderBy.isNotEmpty) 'order_dir': orderDir,
      'with_char_index': false,
      'with_filter_values': false,
      'with_rom_id_index': false,
      ...extra,
    });
    return parseRomPage(body, offset);
  }

  Future<Rom> rom(int id) async {
    final body = await _get(['api', 'roms', '$id']);
    if (body is! Map) throw RommException(500, 'Unexpected response for ROM $id');
    return Rom.parse(body.cast<String, dynamic>());
  }

  /// Updates the signed-in user's tracking data for a ROM.
  Future<RomUserProps> updateRomUser(int romId, Map<String, Object?> props, {bool updateLastPlayed = false}) async {
    // RomM 4+/5 read the fields at the top level; RomM 3.x read them from "data". Send both.
    final req = http.Request(
        'PUT', url(['api', 'roms', '$romId', 'props'], {if (updateLastPlayed) 'update_last_played': true}))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({...props, 'data': props});
    final res = await _call(req);
    return RomUserProps.parse(res is Map ? res.cast<String, dynamic>() : null);
  }

  Future<void> setRaUsername(int userId, String raUsername) async {
    final req = http.MultipartRequest('PUT', url(['api', 'users', '$userId']))
      ..fields['ra_username'] = raUsername;
    await _call(req);
  }

  /// Asks RomM to re-pull the user's RetroAchievements progression.
  Future<void> refreshAchievements(int userId) async {
    final req = http.Request('POST', url(['api', 'users', '$userId', 'ra', 'refresh']))
      ..headers['Content-Type'] = 'application/json'
      ..body = '{"incremental": false}';
    await _call(req);
  }

  /// Streams a ROM's content. Multi-file ROMs are served as an on-the-fly zip.
  Future<http.StreamedResponse> openContent(Rom rom) =>
      _stream(url(['api', 'roms', '${rom.id}', 'content', rom.multiFile ? '${rom.fsName}.zip' : rom.fsName]));

  /// Streams one file by its file id. Unlike the ROM route, this doesn't depend
  /// on RomM's "file on disk" flag, which can be stale and make that route 404.
  Future<http.StreamedResponse> openFileContent(RomFile f) =>
      _stream(url(['api', 'roms', '${f.id}', 'files', 'content', f.name]));

  Future<http.StreamedResponse> _stream(Uri u) async {
    final req = http.Request('GET', u)..headers.addAll(authHeaders);
    final res = await httpClient.send(req);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final body = await res.stream.bytesToString();
      throw RommException(res.statusCode, _errorText(res.statusCode, body));
    }
    return res;
  }
}
