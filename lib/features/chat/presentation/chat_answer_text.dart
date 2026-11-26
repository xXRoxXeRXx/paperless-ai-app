import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';

/// One run of an answer text: plain text, or a marker such as `[1]` that
/// cites one of the answer's Sources.
typedef AnswerPart = ({String text, ChatSource? source});

/// Splits [text] into plain runs and the markers that cite one of
/// [sources]. A marker without a matching Source (the AI may invent one)
/// stays plain text, as does a marker still cut in half while streaming.
List<AnswerPart> answerParts(String text, List<ChatSource> sources) {
  final byNumber = {for (final s in sources) s.number: s};
  final parts = <AnswerPart>[];
  final plain = StringBuffer();
  var index = 0;
  for (final match in RegExp(r'\[(\d+)\]').allMatches(text)) {
    final source = byNumber[int.parse(match.group(1)!)];
    if (source == null) continue;
    plain.write(text.substring(index, match.start));
    if (plain.isNotEmpty) parts.add((text: plain.toString(), source: null));
    plain.clear();
    parts.add((text: match.group(0)!, source: source));
    index = match.end;
  }
  plain.write(text.substring(index));
  if (plain.isNotEmpty) parts.add((text: plain.toString(), source: null));
  return parts;
}

/// An answer text with its Source markers shown as small numbered badges
/// that name their Source. Tapping a marker calls [onOpenSource].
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
    final style = Theme.of(context).textTheme.bodyLarge;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          for (final part in answerParts(text, sources))
            if (part.source case final source?)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: SourceMarker(
                  source: source,
                  onTap: onOpenSource == null
                      ? null
                      : () => onOpenSource!(source),
                ),
              )
            else
              TextSpan(text: part.text),
        ],
      ),
    );
  }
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
