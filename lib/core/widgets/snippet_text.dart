import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// One run of a search snippet: plain or highlighted.
typedef SnippetPart = ({String text, bool highlighted});

/// Splits a snippet from the Instance into plain and highlighted runs.
///
/// `<mark>…</mark>` becomes a highlighted run. Every other tag is dropped
/// and the basic HTML entities are decoded, so nothing is ever rendered
/// as HTML.
List<SnippetPart> snippetParts(String snippet) {
  final parts = <SnippetPart>[];
  var highlighted = false;
  final buffer = StringBuffer();
  void flush() {
    if (buffer.isEmpty) return;
    final text = _decodeEntities(buffer.toString());
    buffer.clear();
    if (parts.isNotEmpty && parts.last.highlighted == highlighted) {
      final last = parts.removeLast();
      parts.add((text: last.text + text, highlighted: highlighted));
    } else {
      parts.add((text: text, highlighted: highlighted));
    }
  }

  final tag = RegExp(r'<\s*(/?)\s*([a-zA-Z][a-zA-Z0-9]*)[^>]*>');
  var index = 0;
  for (final match in tag.allMatches(snippet)) {
    buffer.write(snippet.substring(index, match.start));
    index = match.end;
    if (match.group(2)!.toLowerCase() != 'mark') continue;
    flush();
    highlighted = match.group(1)!.isEmpty;
  }
  buffer.write(snippet.substring(index));
  flush();
  return parts;
}

String _decodeEntities(String text) => text.replaceAllMapped(
  RegExp(r'&(amp|lt|gt|quot|apos|#39|nbsp);'),
  (m) => switch (m.group(1)) {
    'amp' => '&',
    'lt' => '<',
    'gt' => '>',
    'quot' => '"',
    'apos' || '#39' => "'",
    _ => ' ',
  },
);

/// A search snippet with its highlights in bold, cut off after [maxLines]
/// lines; a null [maxLines] shows all of it.
class SnippetText extends StatelessWidget {
  const SnippetText(
    this.snippet, {
    super.key,
    this.maxLines = 3,
    this.textStyle,
  });

  final String snippet;
  final int? maxLines;

  /// The style of the plain runs; null uses bodySmall. The colour is
  /// always onSurfaceVariant.
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (textStyle ?? theme.textTheme.bodySmall)?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final part in snippetParts(snippet))
            TextSpan(
              text: part.text,
              style: part.highlighted
                  ? TextStyle(
                      fontWeight: AppTypeTokens.strongEmphasis,
                      color: theme.colorScheme.onSurface,
                    )
                  : null,
            ),
        ],
      ),
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}
