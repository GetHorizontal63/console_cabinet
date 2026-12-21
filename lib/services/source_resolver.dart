import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/catalog.dart';

enum ResolvedKind {
  /// The app downloads [ResolvedSource.url] itself.
  download,

  /// Open [ResolvedSource.url] in the Play Store.
  store,

  /// Open [ResolvedSource.url] in the browser.
  page,
}

class ResolvedSource {
  ResolvedSource(this.kind, this.url, {this.fileName, this.version = ''});
  final ResolvedKind kind;
  final String url;
  final String? fileName;
  final String version;
}

class ResolveException implements Exception {
  ResolveException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Turns a catalog [Source] into a concrete download link, looking up the
/// latest release where the source is a release feed.
class SourceResolver {
  SourceResolver({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static const _headers = {
    'Accept': 'application/json',
    'User-Agent': 'ConsoleCabinet',
  };

  Future<ResolvedSource> resolve(Source s) async {
    switch (s.type) {
      case 'direct':
        final url = s.url!;
        return ResolvedSource(ResolvedKind.download, url,
            fileName: Uri.parse(url).pathSegments.last, version: _versionFromUrl(url));
      case 'github_release':
        final path = s.tag == null ? 'latest' : 'tags/${s.tag}';
        return _fromRelease(
            Uri.parse('https://api.github.com/repos/${s.repo}/releases/$path'), s.asset!);
      case 'forgejo_release':
        final path = s.tag == null ? 'latest' : 'tags/${s.tag}';
        return _fromRelease(
            Uri.parse('https://${s.host}/api/v1/repos/${s.repo}/releases/$path'), s.asset!);
      case 'fdroid':
        final j = await _getJson(Uri.parse('https://f-droid.org/api/v1/packages/${s.package}'));
        final code = j['suggestedVersionCode'];
        if (code == null) throw ResolveException('F-Droid has no build of ${s.package}.');
        final name = '${s.package}_$code.apk';
        return ResolvedSource(ResolvedKind.download, 'https://f-droid.org/repo/$name',
            fileName: name, version: '$code');
      case 'play_store':
        final url = s.package != null
            ? 'https://play.google.com/store/apps/details?id=${s.package}'
            : 'https://play.google.com/store/search?q=${Uri.encodeComponent(s.query ?? '')}&c=apps';
        return ResolvedSource(ResolvedKind.store, url);
      case 'page':
        return ResolvedSource(ResolvedKind.page, s.url!);
      default:
        throw ResolveException('Unknown source type "${s.type}".');
    }
  }

  Future<ResolvedSource> _fromRelease(Uri api, String assetPattern) async {
    final j = await _getJson(api);
    final re = RegExp(assetPattern);
    for (final a in (j['assets'] as List? ?? const [])) {
      final name = a['name'] as String? ?? '';
      if (re.hasMatch(name)) {
        return ResolvedSource(ResolvedKind.download, a['browser_download_url'] as String,
            fileName: name, version: j['tag_name'] as String? ?? '');
      }
    }
    throw ResolveException(
        'The latest release (${j['tag_name']}) has no file matching $assetPattern.');
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    if (res.statusCode == 403 || res.statusCode == 429) {
      throw ResolveException('Rate limited by ${uri.host}. Try again in a few minutes.');
    }
    if (res.statusCode == 451) {
      throw ResolveException('This project was taken down at ${uri.host}.');
    }
    if (res.statusCode != 200) {
      throw ResolveException('${uri.host} returned HTTP ${res.statusCode}.');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  /// Best-effort version label from a pinned URL such as .../stable/1.22.2/...
  static String _versionFromUrl(String url) {
    final m = RegExp(r'/(?:stable|releases)/([^/]+)/').firstMatch(url);
    return m?.group(1) ?? '';
  }
}
