import 'dart:io';

import 'package:http/http.dart' as http;

typedef Progress = void Function(int received, int? total);

class Downloader {
  Downloader({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  /// Streams [url] into [dest], reporting progress. Writes to a .part file
  /// first so an interrupted download never looks complete.
  Future<File> download(String url, File dest, {Progress? onProgress}) async {
    await dest.parent.create(recursive: true);
    final req = http.Request('GET', Uri.parse(url))..headers['User-Agent'] = 'ConsoleCabinet';
    final res = await _client.send(req);
    if (res.statusCode != 200) {
      throw HttpException('Download failed: HTTP ${res.statusCode}', uri: Uri.parse(url));
    }
    final part = File('${dest.path}.part');
    final sink = part.openWrite();
    var received = 0;
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, res.contentLength);
      }
      await sink.close();
    } catch (_) {
      await sink.close();
      if (await part.exists()) await part.delete();
      rethrow;
    }
    if (await dest.exists()) await dest.delete();
    return part.rename(dest.path);
  }
}
