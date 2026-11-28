import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_markdown_view.dart';
import '../../../core/widgets/app_tap_target.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';

/// An answer text, rendered as selectable Markdown, with its Source
/// markers shown as small numbered badges that name their Source. A marker
/// without a matching Source (the AI may invent one) stays plain text, as
/// does a marker still cut in half while streaming. Raw HTML in the answer
/// is never rendered, and images are shown only by their alt text: the
/// answer never loads anything from the network. Tapping a marker calls
/// [onOpenSource]; tapping an `http`/`https` link calls [onOpenLink].
class ChatAnswerText extends StatelessWidget {
  const ChatAnswerText({
    super.key,
    required this.text,
    required this.sources,
    this.onOpenSource,
    this.onOpenLink,
  });

  final String text;
  final List<ChatSource> sources;

  /// Opens the Source a tapped marker cites.
  final ValueChanged<ChatSource>? onOpenSource;

  /// Called when the user taps an `http`/`https` link in the answer.
  final ValueChanged<Uri>? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final byNumber = {for (final s in sources) s.number: s};
    final onOpen = onOpenSource;
    return AppMarkdownView(
      data: text,
      onTapLink: onOpenLink,
      inlines: [
        AppMarkdownInline(
          // `[n]` counts only when n is the number of one of the answer's
          // Sources; any other number stays text. A number too long to
          // read is no Source's number either.
          pattern: r'\[(\d+)\]',
          recognise: (match) {
            final number = int.tryParse(match[1]!);
            return byNumber.containsKey(number) ? '$number' : null;
          },
          build: (context, value) {
            final source = byNumber[int.parse(value)]!;
            return SourceMarker(
              source: source,
              onTap: onOpen == null ? null : () => onOpen(source),
            );
          },
        ),
      ],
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
      child: AppTapTarget(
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
