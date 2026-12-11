import 'package:markdown/markdown.dart' as md;

/// [markdown] (GitHub flavour, as [AppMarkdownView] shows it) as plain text
/// to hand on, such as to the clipboard or another app: no emphasis or
/// heading markers, list items with a bullet or their number, a link as
/// its text with the address after it, an image as its alt text, and each
/// table row as one line of `Header: value` pairs. Raw HTML stays as text,
/// as the view shows it. Blocks are separated by a blank line.
String markdownToPlainText(String markdown) {
  final document = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  final nodes = document.parseLines(
    markdown.replaceAll('\r\n', '\n').split('\n'),
  );
  return _blocks(nodes).trim();
}

const _blockTags = {
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'ul',
  'ol',
  'li',
  'blockquote',
  'pre',
  'hr',
  'table',
};

/// Block nodes, one after the other with a blank line between them.
String _blocks(List<md.Node> nodes) =>
    [for (final node in nodes) _block(node)]
        .where((text) => text.trim().isNotEmpty)
        .join('\n\n');

String _block(md.Node node) {
  if (node is! md.Element) return node.textContent;
  return switch (node.tag) {
    'ul' || 'ol' => _list(node),
    'blockquote' => _prefixLines(_blocks(_children(node)), '> '),
    'pre' => node.textContent.trimRight(),
    'hr' => '———',
    'table' => _table(node),
    _ => _inline(_children(node)),
  };
}

String _list(md.Element list) {
  final ordered = list.tag == 'ol';
  var number = int.tryParse(list.attributes['start'] ?? '') ?? 1;
  final items = <String>[];
  for (final item in _children(list)) {
    final marker = ordered ? '${number++}. ' : '• ';
    final body = _listItem(item);
    final indent = ' ' * marker.length;
    final lines = body.split('\n');
    items.add(
      [
        '$marker${lines.first}',
        for (final line in lines.skip(1)) line.isEmpty ? '' : '$indent$line',
      ].join('\n'),
    );
  }
  return items.join('\n');
}

/// An item's text: its inline text and nested blocks, each on own lines.
String _listItem(md.Node item) {
  final children = _children(item);
  final parts = <String>[];
  final inline = <md.Node>[];
  void flushInline() {
    if (inline.isEmpty) return;
    parts.add(_inline(inline));
    inline.clear();
  }

  for (final child in children) {
    if (child is md.Element && _blockTags.contains(child.tag)) {
      flushInline();
      parts.add(_block(child));
    } else {
      inline.add(child);
    }
  }
  flushInline();
  return parts.where((p) => p.trim().isNotEmpty).join('\n');
}

String _table(md.Element table) {
  final rows = [
    for (final section in _children(table))
      for (final row in _children(section))
        if (row is md.Element && row.tag == 'tr')
          [for (final cell in _children(row)) _inline(_children(cell)).trim()],
  ];
  if (rows.isEmpty) return '';
  final header = rows.first;
  final body = rows.skip(1).toList();
  if (body.isEmpty) return header.where((c) => c.isNotEmpty).join(' · ');
  return [
    for (final row in body)
      [
        for (final (i, cell) in row.indexed)
          if (cell.isNotEmpty)
            i < header.length && header[i].isNotEmpty
                ? '${header[i]}: $cell'
                : cell,
      ].join(' · '),
  ].where((line) => line.isNotEmpty).join('\n');
}

String _inline(List<md.Node> nodes) {
  final buffer = StringBuffer();
  for (final node in nodes) {
    if (node is! md.Element) {
      buffer.write(node.textContent);
      continue;
    }
    switch (node.tag) {
      case 'br':
        buffer.write('\n');
      case 'img':
        buffer.write(node.attributes['alt'] ?? '');
      case 'input' when node.attributes['type'] == 'checkbox':
        buffer.write(node.attributes.containsKey('checked') ? '☑ ' : '☐ ');
      case 'a':
        final text = _inline(_children(node));
        final href = node.attributes['href'] ?? '';
        buffer.write(
          href.isEmpty || text == href || 'mailto:$text' == href
              ? text
              : '$text ($href)',
        );
      default:
        buffer.write(_inline(_children(node)));
    }
  }
  return buffer.toString();
}

List<md.Node> _children(md.Node node) =>
    node is md.Element ? node.children ?? const [] : const [];

String _prefixLines(String text, String prefix) =>
    text.split('\n').map((line) => '$prefix$line'.trimRight()).join('\n');
