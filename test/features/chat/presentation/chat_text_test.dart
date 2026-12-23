import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/features/chat/data/chat_event.dart';
import 'package:paperless_ai/features/chat/presentation/chat_text.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('de'));

  test('a known status is translated, any other shown as received', () {
    for (final (step, text) in [
      (ChatStep.understanding, l10n.chatStatusUnderstanding),
      (ChatStep.searching, l10n.chatStatusSearching),
      (ChatStep.writing, l10n.chatStatusWriting),
      (ChatStep.indexEmpty, l10n.chatStatusIndexEmpty),
      (ChatStep.documentLong, l10n.chatStatusDocumentLong),
      (null, 'Reading the stars…'),
    ]) {
      expect(
        chatStatusText(l10n, ChatStatus('Reading the stars…', step: step)),
        text,
      );
    }
  });

  test('a failure names its reason', () {
    for (final (failure, text) in [
      (const ChatNotConfiguredError(), l10n.chatErrorNotConfigured),
      (const ConflictError(code: chatAiDisabledCode), l10n.accessChatDisabled),
      (const ConflictError(), l10n.chatErrorDisabled),
      (
        const ChatStreamError('x', reason: ChatErrorReason.generating),
        l10n.chatErrorGenerating,
      ),
      (
        const ChatStreamError('x', reason: ChatErrorReason.noContent),
        l10n.chatErrorNoContent,
      ),
      (
        const ChatStreamError('x', reason: ChatErrorReason.documentUnavailable),
        l10n.chatErrorDocumentUnavailable,
      ),
      (const ChatStreamError('x'), l10n.chatErrorAnswer('x')),
      (const NotFoundError(), l10n.chatErrorDocumentUnavailable),
    ]) {
      expect(chatFailureText(l10n, failure), text);
    }
  });
}
