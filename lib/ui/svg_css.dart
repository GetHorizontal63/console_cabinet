/// flutter_svg ignores `<style>` blocks, so an SVG that colours its shapes
/// through CSS classes (RomM's platform artwork does: `.cls-3 { fill: #4c4c4d }`)
/// paints every shape in the default black. This copies each simple rule
/// (`tag`, `.class`, `#id`, `tag.class`, comma lists) onto the elements it
/// matches as an inline `style` attribute, which flutter_svg does read, and
/// drops the `<style>` blocks.
///
/// Rules are applied in CSS order: lower specificity first, then source
/// order, and an element's own `style` attribute always wins.
String inlineSvgCss(String svg) {
  final styleBlock = RegExp(r'<style\b[^>]*>([\s\S]*?)</style\s*>', caseSensitive: false);
  final blocks = styleBlock.allMatches(svg).map((m) => m.group(1)!).toList();
  if (blocks.isEmpty) return svg;

  final rules = <_Rule>[];
  var order = 0;
  for (var css in blocks) {
    css = css
        .replaceAll(RegExp(r'<!\[CDATA\[|\]\]>'), '')
        .replaceAll(RegExp(r'/\*[\s\S]*?\*/'), '');
    for (final m in RegExp(r'([^{}@]+)\{([^{}]*)\}').allMatches(css)) {
      final decls = _declarations(m.group(2)!);
      if (decls.isEmpty) continue;
      for (final raw in m.group(1)!.split(',')) {
        final sel = _Selector.parse(raw.trim());
        if (sel != null) rules.add(_Rule(sel, decls, order++));
      }
    }
  }
  var out = svg.replaceAll(styleBlock, '');
  if (rules.isEmpty) return out;
  rules.sort((a, b) {
    final s = a.selector.specificity.compareTo(b.selector.specificity);
    return s != 0 ? s : a.order.compareTo(b.order);
  });

  // Opening and self-closing tags. Attribute values never contain '>' in
  // practice; quoted values are matched whole so '/' inside them is safe.
  final tag = RegExp(r'''<([A-Za-z][\w:.-]*)((?:\s+[^\s=>/]+(?:\s*=\s*(?:"[^"]*"|'[^']*'))?)*)\s*(/?)>''');
  out = out.replaceAllMapped(tag, (m) {
    final name = m.group(1)!;
    final attrs = m.group(2) ?? '';
    final classes = (_attr(attrs, 'class') ?? '').split(RegExp(r'\s+')).where((c) => c.isNotEmpty).toSet();
    final id = _attr(attrs, 'id');
    final merged = <String, String>{};
    for (final r in rules) {
      if (r.selector.matches(name, classes, id)) merged.addAll(r.decls);
    }
    if (merged.isEmpty) return m.group(0)!;
    final own = _attr(attrs, 'style');
    if (own != null) merged.addAll(_declarations(own));
    final style = merged.entries.map((e) => '${e.key}:${e.value}').join(';').replaceAll('"', "'");
    final rest = attrs.replaceAll(RegExp(r'''\s+style\s*=\s*("[^"]*"|'[^']*')'''), '');
    return '<$name$rest style="$style"${m.group(3)!.isEmpty ? '' : ' /'}>';
  });
  return out;
}

String? _attr(String attrs, String name) {
  final m = RegExp('(?:^|\\s)$name\\s*=\\s*("([^"]*)"|\'([^\']*)\')').firstMatch(attrs);
  return m == null ? null : (m.group(2) ?? m.group(3));
}

Map<String, String> _declarations(String body) {
  final out = <String, String>{};
  for (final d in body.split(';')) {
    final i = d.indexOf(':');
    if (i <= 0) continue;
    final k = d.substring(0, i).trim().toLowerCase();
    final v = d.substring(i + 1).replaceAll(RegExp(r'\s*!important\s*$'), '').trim();
    if (k.isNotEmpty && v.isNotEmpty) out[k] = v;
  }
  return out;
}

class _Rule {
  _Rule(this.selector, this.decls, this.order);
  final _Selector selector;
  final Map<String, String> decls;
  final int order;
}

/// One compound selector without combinators: `tag`, `.a.b`, `#id`, `tag.a`, `*`.
class _Selector {
  _Selector(this.tag, this.classes, this.id);
  final String? tag;
  final Set<String> classes;
  final String? id;

  static _Selector? parse(String s) {
    if (s.isEmpty || RegExp(r'[\s>+~\[:]').hasMatch(s)) return null; // descendant, attribute, pseudo: skip
    final m = RegExp(r'^(\*|[A-Za-z][\w-]*)?((?:[.#][\w-]+)*)$').firstMatch(s);
    if (m == null) return null;
    final tag = m.group(1) == '*' ? null : m.group(1);
    final classes = <String>{};
    String? id;
    for (final p in RegExp(r'([.#])([\w-]+)').allMatches(m.group(2)!)) {
      if (p.group(1) == '.') {
        classes.add(p.group(2)!);
      } else {
        id = p.group(2);
      }
    }
    return _Selector(tag, classes, id);
  }

  int get specificity => (id != null ? 10000 : 0) + classes.length * 100 + (tag != null ? 1 : 0);

  bool matches(String name, Set<String> cls, String? elementId) =>
      (tag == null || tag == name) && classes.every(cls.contains) && (id == null || id == elementId);
}
