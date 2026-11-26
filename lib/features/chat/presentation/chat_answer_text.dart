import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';

/// The Markdown element a recognised Source marker such as `[1]` becomes.
const _markerTag = 'source-marker';

/// An answer text, rendered as selectable Markdown, with its Source
/// markers shown as small numbered badges that name their Source. A marker
/// without a matching Source (the AI may invent one) stays plain text, as
/// does a marker still cut in half while streaming. Raw HTML in the answer
/// is never rendered, and images are shown only by their alt text: the
/// answer never loads anything from the network. Tapping a marker calls
/// [onOpenSource].
class ChatAnswerText extends StatelessWidget {
  const ChatAnswerText({
    super.key,
    required this.text,
    required this.sources,
    this.onOpenSource,
  });

  final String text;
  final List<ChatSource> sources;

  /// Opens the Source a tapped marker cites.
  final ValueChanged<ChatSource>? onOpenSource;

  @override
  Widget build(BuildContext context) {
    final byNumber = {for (final s in sources) s.number: s};
    return SelectionArea(
      child: MarkdownBody(
        data: text,
        styleSheet: chatMarkdownStyleSheet(Theme.of(context)),
        extensionSet: md.ExtensionSet.gitHubFlavored,
        inlineSyntaxes: [_SourceMarkerSyntax(byNumber)],
        builders: {_markerTag: _SourceMarkerBuilder(byNumber, onOpenSource)},
        imageBuilder: (uri, title, alt) => Text(alt ?? ''),
      ),
    );
  }
}

/// Recognises `[n]` when n is the number of one of the answer's Sources.
/// Any other number is left to the usual Markdown rules, so it stays text.
class _SourceMarkerSyntax extends md.InlineSyntax {
  _SourceMarkerSyntax(this.byNumber) : super(r'\[(\d+)\]');

  final Map<int, ChatSource> byNumber;

  // An unknown number must not count as a match at all: the parser would
  // otherwise stop at it without consuming it, and never move on.
  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final match = pattern.matchAsPrefix(
      parser.source,
      startMatchPos ?? parser.pos,
    );
    // A number too long to read is no Source's number either.
    final number = match == null ? null : int.tryParse(match[1]!);
    if (number == null || !byNumber.containsKey(number)) return false;
    return super.tryMatch(parser, startMatchPos);
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text(_markerTag, match[1]!));
    return true;
  }
}

/// Builds a recognised marker as a badge inside the text of its paragraph,
/// list item, table cell or quote.
class _SourceMarkerBuilder extends MarkdownElementBuilder {
  _SourceMarkerBuilder(this.byNumber, this.onOpenSource);

  final Map<int, ChatSource> byNumber;
  final ValueChanged<ChatSource>? onOpenSource;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final number = int.tryParse(element.textContent);
    final source = number == null ? null : byNumber[number];
    // Only recognised markers get here; anything else keeps its text.
    if (source == null) return null;
    final onOpen = onOpenSource;
    // A Text whose span is a WidgetSpan merges into the surrounding text,
    // so the badge flows inline instead of breaking the paragraph apart.
    return Text.rich(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: SourceMarker(
          source: source,
          onTap: onOpen == null ? null : () => onOpen(source),
        ),
      ),
    );
  }
}

/// The Markdown look of an answer, taken from the app theme: Material 3
/// Expressive type with emphasised headings, tonal containers for quotes,
/// code and table headers.
MarkdownStyleSheet chatMarkdownStyleSheet(ThemeData theme) {
  final colors = theme.colorScheme;
  final text = theme.textTheme;
  final body = text.bodyLarge?.copyWith(color: colors.onSurface);
  final mono = body?.copyWith(
    fontFamily: 'monospace',
    fontSize: (body.fontSize ?? 16) * 0.875,
    color: colors.onSurfaceVariant,
  );
  TextStyle? heading(TextStyle? style) =>
      style?.copyWith(color: colors.onSurface, fontWeight: FontWeight.w600);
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
    tableHead: body?.copyWith(fontWeight: FontWeight.w600),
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
    tableColumnWidth: const IntrinsicColumnWidth(),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: colors.outlineVariant)),
    ),
  );
}

/// A marker in the answer text: the Source's number in a badge, with a
/// tooltip naming the Source it cites. Tapping it calls [onTap].
class SourceMarker extends StatelessWidget {
  const SourceMarker({super.key, required this.source, this.onTap});

  final ChatSource source;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: AppLocalizations.of(context)
        .chatSourceMarker(source.number, source.title),
    child: Semantics(
      button: onTap != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SourceNumberBadge(source.number),
      ),
    ),
  );
}

/// The number of a Source in a small badge, the same in the answer text
/// and in front of the Source itself.
class SourceNumberBadge extends StatelessWidget {
  const SourceNumberBadge(this.number, {super.key});

  final int number;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacingTokens.xxs),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacingTokens.sm,
        vertical: AppSpacingTokens.xxs,
      ),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: AppRadii.full,
      ),
      child: Text(
        '$number',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onSecondaryContainer,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
