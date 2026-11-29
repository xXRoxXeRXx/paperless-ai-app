import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_brand.dart';
import '../../../core/widgets/app_list_item.dart';
import '../../../core/widgets/app_segmented_list.dart';
import '../../../core/widgets/app_tonal_icon.dart';

/// A question offered before the first one, with an icon for what it is
/// about.
typedef ChatStarterPrompt = ({IconData icon, String text});

/// A conversation before its first question: a header in the style of
/// the Overview's greeting, then the [prompts] as rows of a segmented
/// list; tapping one asks it.
class ChatEmptyView extends StatelessWidget {
  const ChatEmptyView({
    super.key,
    required this.title,
    required this.message,
    required this.prompts,
    required this.onAsk,
  });

  final String title;
  final String message;
  final List<ChatStarterPrompt> prompts;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppBreakpoints.readingWidth,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacingTokens.md),
          children: [
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppAiMark(size: AppSizeTokens.tonalIcon),
            ),
            const SizedBox(height: AppSpacingTokens.md),
            Text(
              title,
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: AppTypeTokens.emphasis,
              ),
            ),
            const SizedBox(height: AppSpacingTokens.xs),
            Text(
              message,
              style: textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (prompts.isNotEmpty) ...[
              const SizedBox(height: AppSpacingTokens.lg),
              AppSegmentedList(
                children: [
                  for (final prompt in prompts)
                    AppListItem(
                      leading: AppListLeading.tonalIcon(
                        prompt.icon,
                        tone: AppIconTone.secondary,
                      ),
                      title: prompt.text,
                      onTap: () => onAsk(prompt.text),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
