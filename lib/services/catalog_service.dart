import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/catalog.dart';

enum CatalogOrigin { bundled, cached, remote }

class LoadedCatalog {
  LoadedCatalog(this.catalog, this.origin);
  final Catalog catalog;
  final CatalogOrigin origin;
}

/// Loads the catalog. The copy on GitHub wins, so broken links can be fixed
/// without shipping a new app release; the last good copy and the one bundled
/// in the app are fallbacks for offline use.
class CatalogService {
  static const remoteUrl =
      'https://raw.githubusercontent.com/GetHorizontal63/console_cabinet/main/catalog/catalog.json';
  static const _bundledAsset = 'catalog/catalog.json';

  Future<File> _cacheFile() async =>
      File(p.join((await getApplicationSupportDirectory()).path, 'catalog.json'));

  Catalog? _parse(String text) {
    try {
      final c = Catalog.fromJson(jsonDecode(text) as Map<String, dynamic>);
      return c.schema == Catalog.supportedSchema && c.consoles.isNotEmpty ? c : null;
    } catch (_) {
      return null;
    }
  }

  Future<LoadedCatalog> load({bool preferRemote = true}) async {
    if (preferRemote) {
      try {
        final res = await http.get(Uri.parse(remoteUrl)).timeout(const Duration(seconds: 10));
        if (res.statusCode == 200) {
          final c = _parse(res.body);
          if (c != null) {
            await (await _cacheFile()).writeAsString(res.body);
            return LoadedCatalog(c, CatalogOrigin.remote);
          }
        }
      } catch (_) {
        // Offline or GitHub unreachable: fall through to local copies.
      }
    }
    try {
      final f = await _cacheFile();
      if (await f.exists()) {
        final c = _parse(await f.readAsString());
        if (c != null) return LoadedCatalog(c, CatalogOrigin.cached);
      }
    } catch (_) {}
    final bundled = _parse(await rootBundle.loadString(_bundledAsset));
    if (bundled == null) throw StateError('The bundled catalog is invalid.');
    return LoadedCatalog(bundled, CatalogOrigin.bundled);
  }
}
