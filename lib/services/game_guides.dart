import 'dart:convert';

import 'package:http/http.dart' as http;

/// Reading matter for the play screen that RomM doesn't have: the game's
/// history from Wikipedia and its walkthrough from StrategyWiki. Both are
/// free (CC BY-SA) MediaWiki sites with public APIs; the panel credits and
/// links them. Results are cached for the run.
class GameGuides {
  GameGuides._();

  static final _http = http.Client();
  static const _headers = {'User-Agent': 'ConsoleCabinet/1.0 (in-game guide panel)', 'Accept': 'application/json'};

  static final _history = <String, Future<WikiArticle?>>{};
  static final _guides = <String, Future<StrategyGuide?>>{};
  static final _pages = <String, Future<List<GuideBlock>>>{};

  /// Title without dump tags like "(USA)" or "[!]".
  static String cleanTitle(String t) =>
      t.replaceAll(RegExp(r'\s*[\(\[][^\)\]]*[\)\]]'), '').replaceAll('_', ' ').trim();

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static Future<Map<String, dynamic>> _get(String host, Map<String, String> q) async {
    final uri = Uri.https(host, '/w/api.php', {...q, 'format': 'json', 'formatversion': '2'});
    final res = await _http.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('$host answered ${res.statusCode}');
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    return body is Map ? body.cast<String, dynamic>() : const {};
  }

  /// Search [host] and pick the best page for [title]: one whose title
  /// matches, else the first hit. Subpages ("Game/World 1") are skipped.
  static Future<String?> _find(String host, String query, String title) async {
    final j = await _get(host, {'action': 'query', 'list': 'search', 'srsearch': query, 'srlimit': '10'});
    final hits = ((j['query']?['search'] as List?) ?? const [])
        .whereType<Map>()
        .map((h) => '${h['title'] ?? ''}')
        .where((t) => t.isNotEmpty && !t.contains('/'))
        .toList();
    if (hits.isEmpty) return null;
    final want = _norm(title);
    return hits.where((h) => _norm(h.replaceAll(RegExp(r'\s*\(.*\)$'), '')) == want).firstOrNull ??
        hits.where((h) => _norm(h).startsWith(want)).firstOrNull ??
        hits.first;
  }

  // ------------------------------------------------------------- Wikipedia

  static Future<WikiArticle?> history(String title, String console) {
    final t = cleanTitle(title);
    return _history.putIfAbsent('$t|$console', () => _loadHistory(t, console));
  }

  static const _skipSections = {
    'references', 'external links', 'notes', 'see also', 'further reading', 'citations', 'bibliography',
    'sources', 'footnotes', 'works cited',
  };

  static Future<WikiArticle?> _loadHistory(String title, String console) async {
    const host = 'en.wikipedia.org';
    final page = await _find(host, '$title $console video game', title) ?? await _find(host, '$title video game', title);
    if (page == null) return null;
    final j = await _get(host, {
      'action': 'query',
      'prop': 'extracts|pageimages',
      'explaintext': '1',
      'exsectionformat': 'wiki',
      'piprop': 'original',
      'redirects': '1',
      'titles': page,
    });
    final pages = (j['query']?['pages'] as List?)?.whereType<Map>().toList() ?? const [];
    if (pages.isEmpty) return null;
    final p = pages.first;
    final text = '${p['extract'] ?? ''}';
    if (text.trim().isEmpty) return null;

    final blocks = <GuideBlock>[];
    int? skipLevel;
    for (final raw in const LineSplitter().convert(text)) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      final h = RegExp(r'^(=+)\s*(.*?)\s*=+$').firstMatch(line);
      if (h != null) {
        final level = h.group(1)!.length;
        final name = h.group(2)!;
        if (skipLevel != null && level > skipLevel) continue;
        skipLevel = _skipSections.contains(name.toLowerCase()) ? level : null;
        if (skipLevel == null) blocks.add(GuideBlock(level <= 2 ? GuideKind.heading : GuideKind.subheading, name));
        continue;
      }
      if (skipLevel != null) continue;
      blocks.add(GuideBlock(GuideKind.paragraph, line));
    }
    // Drop headings left with nothing under them.
    final kept = <GuideBlock>[];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      final isHead = b.kind != GuideKind.paragraph;
      final next = i + 1 < blocks.length ? blocks[i + 1] : null;
      if (isHead && (next == null || (next.kind == GuideKind.heading) || (b.kind == GuideKind.subheading && next.kind == GuideKind.subheading))) {
        continue;
      }
      kept.add(b);
    }
    final name = '${p['title'] ?? page}';
    return WikiArticle(
      title: name,
      url: 'https://en.wikipedia.org/wiki/${Uri.encodeComponent(name.replaceAll(' ', '_'))}',
      image: (p['original'] is Map) ? '${p['original']['source']}' : null,
      blocks: kept,
    );
  }

  // ----------------------------------------------------------- StrategyWiki

  static const _swHost = 'strategywiki.org';

  static Future<StrategyGuide?> guide(String title) {
    final t = cleanTitle(title);
    return _guides.putIfAbsent(t, () => _loadGuide(t));
  }

  static Future<StrategyGuide?> _loadGuide(String title) async {
    final root = await _find(_swHost, title, title);
    if (root == null) return null;
    final j = await _get(_swHost, {
      'action': 'query',
      'list': 'allpages',
      'apprefix': '$root/',
      'apnamespace': '0',
      'aplimit': '200',
      'apfilterredir': 'nonredirects',
    });
    final subs = ((j['query']?['allpages'] as List?) ?? const [])
        .whereType<Map>()
        .map((p) => '${p['title'] ?? ''}')
        .where((t) => t.isNotEmpty)
        .toList();
    return StrategyGuide(root, [root, ...subs]);
  }

  /// One guide page as readable blocks.
  static Future<List<GuideBlock>> page(String pageTitle) => _pages.putIfAbsent(pageTitle, () async {
        final j = await _get(_swHost, {
          'action': 'parse',
          'page': pageTitle,
          'prop': 'text',
          'disableeditsection': '1',
          'disablelimitreport': '1',
          'redirects': '1',
        });
        final html = '${j['parse']?['text'] ?? ''}';
        return htmlToBlocks(html, base: 'https://$_swHost');
      });

  static String pageUrl(String pageTitle) => 'https://$_swHost/wiki/${Uri.encodeComponent(pageTitle.replaceAll(' ', '_'))}'
      .replaceAll('%2F', '/');

  // ------------------------------------------------------------ HTML → text

  static const _blockTags = {
    'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'ul', 'ol', 'dl', 'dd', 'dt', 'tr', 'table',
    'blockquote', 'pre', 'center', 'section', 'figure', 'figcaption',
  };
  static const _voidTags = {'br', 'img', 'hr', 'input', 'meta', 'link', 'wbr', 'source', 'col', 'area'};
  static final _skipClass = RegExp(
      r'''class\s*=\s*["'][^"']*\b(mw-editsection|reference|references|toc|navbox|noprint|metadata|mw-empty-elt|portal|catlinks|printfooter|ambox|hatnote)\b''');

  static String? _attr(String attrs, String name) =>
      RegExp('\\b$name\\s*=\\s*["\']([^"\']*)["\']').firstMatch(attrs)?.group(1);

  static String _decode(String s) => s
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)))
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&ndash;', '–')
      .replaceAll('&mdash;', '—')
      .replaceAll('&amp;', '&');

  static String _clean(String s) => _decode(s)
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s·]+|[\s·]+$'), '')
      .trim();

  /// A forgiving MediaWiki-HTML reader: headings, paragraphs, list items,
  /// table rows (cells joined by ·) and images. Edit links, footnotes,
  /// contents boxes and navigation boxes are left out.
  static List<GuideBlock> htmlToBlocks(String html, {required String base}) {
    final src = html.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    final out = <GuideBlock>[];
    final buf = StringBuffer();
    final open = <String>[];
    String? skipTag;
    var skipDepth = 0;

    void flush() {
      final t = _clean(buf.toString());
      buf.clear();
      if (t.isEmpty) return;
      final ctx = open.isEmpty ? 'p' : open.last;
      final kind = switch (ctx) {
        'h1' || 'h2' => GuideKind.heading,
        'h3' || 'h4' || 'h5' || 'h6' || 'dt' => GuideKind.subheading,
        'li' || 'dd' => GuideKind.bullet,
        'tr' => GuideKind.row,
        _ => GuideKind.paragraph,
      };
      if (out.isNotEmpty && out.last.kind == kind && out.last.text == t) return;
      out.add(GuideBlock(kind, t));
    }

    String abs(String u) => u.startsWith('//') ? 'https:$u' : (u.startsWith('/') ? '$base$u' : u);

    final re = RegExp(r'<(/?)([a-zA-Z][a-zA-Z0-9]*)([^>]*?)(/?)>|([^<]+)|<', dotAll: true);
    for (final m in re.allMatches(src)) {
      final text = m.group(5);
      final tagName = m.group(2);
      if (tagName == null) {
        if (skipTag == null) buf.write(text ?? '<');
        continue;
      }
      final closing = m.group(1) == '/';
      final tag = tagName.toLowerCase();
      final attrs = m.group(3) ?? '';
      final selfClose = m.group(4) == '/' || _voidTags.contains(tag);
      if (skipTag != null) {
        if (tag == skipTag && !selfClose) {
          skipDepth += closing ? -1 : 1;
          if (skipDepth == 0) skipTag = null;
        }
        continue;
      }
      final junk = tag == 'script' ||
          tag == 'style' ||
          (tag == 'sup' && attrs.contains('reference')) ||
          _skipClass.hasMatch(attrs);
      if (!closing && junk) {
        if (!selfClose) {
          skipTag = tag;
          skipDepth = 1;
        }
        continue;
      }
      if (tag == 'img') {
        final s = _attr(attrs, 'src');
        final w = int.tryParse(_attr(attrs, 'width') ?? '') ?? 0;
        if (s != null && w >= 120) {
          flush();
          out.add(GuideBlock(GuideKind.image, _clean(_attr(attrs, 'alt') ?? ''), image: abs(s)));
        }
        continue;
      }
      if (tag == 'br') {
        buf.write(' ');
        continue;
      }
      if (tag == 'td' || tag == 'th') {
        if (closing) buf.write(' · ');
        continue;
      }
      if (_blockTags.contains(tag)) {
        flush();
        if (closing) {
          final i = open.lastIndexOf(tag);
          if (i >= 0) open.removeRange(i, open.length);
        } else if (!selfClose) {
          open.add(tag);
        }
      }
    }
    flush();
    return out;
  }
}

enum GuideKind { heading, subheading, paragraph, bullet, row, image }

class GuideBlock {
  GuideBlock(this.kind, this.text, {this.image});
  final GuideKind kind;
  final String text;
  final String? image;
}

class WikiArticle {
  WikiArticle({required this.title, required this.url, required this.image, required this.blocks});
  final String title;
  final String url;
  final String? image;
  final List<GuideBlock> blocks;
}

class StrategyGuide {
  StrategyGuide(this.root, this.pages);
  final String root;

  /// The overview page first, then every chapter page under it.
  final List<String> pages;

  String chapterName(String page) =>
      page == root ? 'Overview' : page.substring(root.length + 1).replaceAll('_', ' ').replaceAll('/', ' › ');
}
