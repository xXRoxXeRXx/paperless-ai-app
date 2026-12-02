import 'package:flutter/foundation.dart';

import '../../../core/widgets/snippet_text.dart';

/// Location inside a Document passed when opening it from a Chat Source:
/// an optional 1-based PDF page and/or the Source's passage text.
@immutable
class DocumentPassage {
  const DocumentPassage({this.page, this.snippet});

  /// 1-based PDF page number, when provided by the Instance.
  final int? page;

  /// Raw passage text from the Chat Source (may contain `<mark>` tags).
  final String? snippet;

  /// Whether this passage carries neither a usable page number nor text.
  bool get isEmpty =>
      (page == null || page! < 1) &&
      (snippet == null || snippet!.trim().isEmpty);

  /// The 1-based page clamped to `1..pageCount`, or null if no valid page is set.
  int? clampedPage(int pageCount) {
    final p = page;
    if (p == null || p < 1 || pageCount < 1) return null;
    return p.clamp(1, pageCount);
  }

  /// Ordered, case-insensitive [RegExp] search patterns derived from [snippet].
  List<RegExp> searchPatterns() {
    final text = snippet;
    if (text == null || text.trim().isEmpty) return const [];
    return passageSearchPatterns(text);
  }

  @override
  bool operator ==(Object other) =>
      other is DocumentPassage &&
      other.page == page &&
      other.snippet == snippet;

  @override
  int get hashCode => Object.hash(page, snippet);

  @override
  String toString() => 'DocumentPassage(page: $page, snippet: $snippet)';
}

const _primaryWordLimit = 8;
const _fallbackWordLimit = 4;

/// Turns a raw Chat Source [snippet] into ordered, case-insensitive [RegExp]
/// search patterns for `pdfrx` text search.
///
/// Strips `<mark>`/HTML tags and entities via [snippetParts], removes leading
/// and trailing ellipses, and joins words with `\s+` so PDF line breaks match.
/// For long snippets, prefers the first `<mark>`-highlighted region and emits
/// a shorter fallback pattern in case OCR differs across a longer span.
List<RegExp> passageSearchPatterns(String snippet) {
  final parts = snippetParts(snippet);
  final buffer = StringBuffer();
  int? rawHighlightOffset;
  var highlightWords = const <String>[];
  for (final part in parts) {
    if (part.highlighted && rawHighlightOffset == null) {
      final words = _extractWords(part.text);
      if (words.isNotEmpty) {
        rawHighlightOffset = buffer.length;
        highlightWords = words;
      }
    }
    buffer.write(part.text);
  }

  final raw = buffer.toString();
  final leadingMatch = _leadingEdges.firstMatch(raw);
  final leadingTrimmed = leadingMatch?.end ?? 0;
  final cleaned = raw.replaceAll(_edgeEllipses, '').trim();
  if (cleaned.isEmpty) return const [];

  final wordMatches = _nonWhitespace.allMatches(cleaned).toList();
  final allWords = [for (final m in wordMatches) m.group(0)!];
  if (allWords.isEmpty) return const [];

  final candidates = <List<String>>[];

  if (rawHighlightOffset != null && highlightWords.isNotEmpty) {
    final adjustedOffset = (rawHighlightOffset - leadingTrimmed).clamp(
      0,
      cleaned.length,
    );
    var start = wordMatches.indexWhere((m) => m.end > adjustedOffset);
    if (start < 0) start = 0;
    final primaryEnd = (start + _primaryWordLimit).clamp(0, allWords.length);
    candidates.add(allWords.sublist(start, primaryEnd));
    candidates.add(
      highlightWords.length <= _fallbackWordLimit
          ? highlightWords
          : highlightWords.sublist(0, _fallbackWordLimit),
    );
  } else {
    candidates.add(
      allWords.length <= _primaryWordLimit
          ? allWords
          : allWords.sublist(0, _primaryWordLimit),
    );
    if (allWords.length > _fallbackWordLimit) {
      candidates.add(allWords.sublist(0, _fallbackWordLimit));
    }
  }

  final seen = <String>{};
  final patterns = <RegExp>[];
  for (final words in candidates) {
    if (words.isEmpty) continue;
    final source = words.map(RegExp.escape).join(r'\s+');
    if (seen.add(source)) {
      patterns.add(RegExp(source, caseSensitive: false));
    }
  }
  return patterns;
}

final _leadingEdges = RegExp(r'^[\s.\u2026]+');
final _edgeEllipses = RegExp(r'^[\s.\u2026]+|[\s.\u2026]+$');
final _nonWhitespace = RegExp(r'\S+');

List<String> _extractWords(String text) {
  final cleaned = text.replaceAll(_edgeEllipses, '').trim();
  if (cleaned.isEmpty) return const [];
  return _nonWhitespace.allMatches(cleaned).map((m) => m.group(0)!).toList();
}
