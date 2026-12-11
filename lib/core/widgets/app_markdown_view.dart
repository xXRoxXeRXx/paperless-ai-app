import 'dart:math' as math;

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import 'app_selectable_area.dart';

/// A piece of inline text an [AppMarkdownView] shows as a widget of the
/// caller's making, such as a numbered badge for `[1]`.
///
/// Wherever [pattern] matches inside running text (not inside code),
/// [recognise] decides whether the match counts: it returns the value to
/// build from, or null to leave the text to the usual Markdown rules.
/// [build] then makes the widget that flows inline in place of the match.
class AppMarkdownInline {
  const AppMarkdownInline({
    required this.pattern,
    required this.recognise,
    required this.build,
  });

  final String pattern;
  final String? Function(Match match) recognise;
  final Widget Function(BuildContext context, String value) build;
}

/// Selectable Markdown (GitHub flavour) in the app's look. Raw HTML is
/// never rendered, and images are shown only by their alt text, so the
/// view never loads anything from the network. Feature code uses this
/// wrapper, never a Markdown package directly.
class AppMarkdownView extends StatelessWidget {
  const AppMarkdownView({
    super.key,
    required this.data,
    this.inlines = const [],
    this.onTapLink,
  });

  final String data;

  /// Inline text shown as widgets, tried in order.
  final List<AppMarkdownInline> inlines;

  /// Called when the user taps an `http` or `https` link. Links with any
  /// other scheme are ignored.
  final ValueChanged<Uri>? onTapLink;

  @override
  Widget build(BuildContext context) {
    final tagged = [
      for (final (i, inline) in inlines.indexed) ('app-inline-$i', inline),
    ];
    final tapLink = onTapLink;
    return AppSelectableArea(
      child: MarkdownBody(
        data: data,
        styleSheet: appMarkdownStyleSheet(
          Theme.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        ),
        extensionSet: md.ExtensionSet.gitHubFlavored,
        inlineSyntaxes: [
          for (final (tag, inline) in tagged) _InlineSyntax(tag, inline),
        ],
        builders: {
          for (final (tag, inline) in tagged) tag: _InlineBuilder(inline),
        },
        imageBuilder: (uri, title, alt) => Text(alt ?? ''),
        onTapLink: tapLink == null
            ? null
            : (text, href, title) {
                final uri = _parseWebLink(href);
                if (uri != null) tapLink(uri);
              },
      ),
    );
  }
}

/// Parses [href] as an `http` or `https` link with a host; null otherwise.
Uri? _parseWebLink(String? href) {
  if (href == null || href.isEmpty) return null;
  final uri = Uri.tryParse(href.trim());
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  return uri;
}

/// Turns a recognised match into an element named [tag] that carries the
/// recognised value. An unrecognised match does not count at all.
class _InlineSyntax extends md.InlineSyntax {
  _InlineSyntax(this.tag, this.inline) : super(inline.pattern);

  final String tag;
  final AppMarkdownInline inline;

  // An unrecognised match must not count as a match at all: the parser
  // would otherwise stop at it without consuming it, and never move on.
  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final match = pattern.matchAsPrefix(
      parser.source,
      startMatchPos ?? parser.pos,
    );
    if (match == null || inline.recognise(match) == null) return false;
    return super.tryMatch(parser, startMatchPos);
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(tag, inline.recognise(match)!));
    return true;
  }
}

/// Builds a recognised element as a widget inside the text of its
/// paragraph, list item, table cell or quote.
class _InlineBuilder extends MarkdownElementBuilder {
  _InlineBuilder(this.inline);

  final AppMarkdownInline inline;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    // A Text whose span is a WidgetSpan merges into the surrounding text,
    // so the widget flows inline instead of breaking the paragraph apart.
    return Text.rich(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: inline.build(context, element.textContent),
      ),
    );
  }
}

/// The Markdown look, taken from the app theme: Material 3 Expressive type
/// with emphasised headings, tonal containers for quotes, code and table
/// headers. A table wider than the view scrolls sideways under a scrollbar
/// that stays visible, and a long cell wraps instead of widening its column
/// past [_maxCellEms] times the body font size (scaled by [textScaler]).
MarkdownStyleSheet appMarkdownStyleSheet(
  ThemeData theme, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final colors = theme.colorScheme;
  final text = theme.textTheme;
  final body = text.bodyLarge?.copyWith(color: colors.onSurface);
  final mono = body?.copyWith(
    fontFamily: AppTypeTokens.monospaceFamily,
    fontSize: body.fontSize == null
        ? null
        : body.fontSize! * AppTypeTokens.monospaceScale,
    color: colors.onSurfaceVariant,
  );
  TextStyle? heading(TextStyle? style) => style?.copyWith(
    color: colors.onSurface,
    fontWeight: AppTypeTokens.emphasis,
  );
  final outline = BorderSide(color: colors.outlineVariant);
  const cellPadding = EdgeInsets.symmetric(
    horizontal: AppSpacingTokens.sm,
    vertical: AppSpacingTokens.xs,
  );
  return MarkdownStyleSheet(
    p: body,
    a: body?.copyWith(
      color: colors.primary,
      decoration: TextDecoration.underline,
      decorationColor: colors.primary,
    ),
    em: const TextStyle(fontStyle: FontStyle.italic),
    strong: const TextStyle(fontWeight: FontWeight.bold),
    del: const TextStyle(decoration: TextDecoration.lineThrough),
    h1: heading(text.headlineSmall),
    h2: heading(text.titleLarge),
    h3: heading(text.titleMedium),
    h4: heading(text.titleSmall),
    h5: heading(text.titleSmall),
    h6: heading(text.titleSmall),
    h1Padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
    h2Padding: const EdgeInsets.only(top: AppSpacingTokens.sm),
    h3Padding: const EdgeInsets.only(top: AppSpacingTokens.xs),
    blockSpacing: AppSpacingTokens.sm,
    listIndent: AppSpacingTokens.lg,
    listBullet: body,
    checkbox: body,
    img: body,
    blockquote: body?.copyWith(color: colors.onSurfaceVariant),
    blockquotePadding: const EdgeInsets.symmetric(
      horizontal: AppSpacingTokens.md,
      vertical: AppSpacingTokens.sm,
    ),
    blockquoteDecoration: BoxDecoration(
      color: colors.surfaceContainerLow,
      border: Border(
        left: BorderSide(color: colors.primary, width: AppSpacingTokens.xs),
      ),
      borderRadius: const BorderRadius.horizontal(
        right: Radius.circular(AppShapeTokens.small),
      ),
    ),
    code: mono?.copyWith(backgroundColor: colors.surfaceContainerHighest),
    codeblockPadding: const EdgeInsets.all(AppSpacingTokens.md),
    codeblockDecoration: BoxDecoration(
      color: colors.surfaceContainerHighest,
      borderRadius: AppRadii.medium,
    ),
    tableHead: body?.copyWith(fontWeight: AppTypeTokens.emphasis),
    tableBody: body,
    tableBorder: TableBorder(
      top: outline,
      bottom: outline,
      left: outline,
      right: outline,
      horizontalInside: outline,
      verticalInside: outline,
      borderRadius: const BorderRadius.all(
        Radius.circular(AppShapeTokens.small),
      ),
    ),
    tableCellsPadding: cellPadding,
    tableHeadCellsPadding: cellPadding,
    tableHeadCellsDecoration: BoxDecoration(color: colors.surfaceContainerHigh),
    tableColumnWidth: _CappedIntrinsicColumnWidth(
      textScaler.scale(body?.fontSize ?? 16) * _maxCellEms,
    ),
    tableScrollbarThumbVisibility: true,
    // Room below the table for the scrollbar, so it never covers a row.
    tablePadding: const EdgeInsets.only(bottom: AppSpacingTokens.smd),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: colors.outlineVariant)),
    ),
  );
}

/// How wide a table cell may grow, in multiples of the body font size,
/// before its text wraps.
const _maxCellEms = 16.0;

/// A column as wide as its widest cell, but no wider than [maxWidth]
/// unless a single word needs more: a long cell wraps instead of pushing
/// the table far off screen. It stays an [IntrinsicColumnWidth] because
/// the Markdown package scrolls a table sideways only for that kind (or a
/// fixed width).
class _CappedIntrinsicColumnWidth extends IntrinsicColumnWidth {
  const _CappedIntrinsicColumnWidth(this.maxWidth);

  final double maxWidth;

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) {
    final natural = super.maxIntrinsicWidth(cells, containerWidth);
    final longestWord = super.minIntrinsicWidth(cells, containerWidth);
    return math.max(longestWord, math.min(natural, maxWidth));
  }
}
