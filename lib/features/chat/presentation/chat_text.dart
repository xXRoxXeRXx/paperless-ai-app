import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';
import '../data/chat_message.dart';

/// The translated text of [status]; one the app does not know is shown as
/// received so newer Instance versions keep working.
String chatStatusText(AppLocalizations l10n, ChatStatus status) =>
    switch (status.step) {
      ChatStep.understanding => l10n.chatStatusUnderstanding,
      ChatStep.searching => l10n.chatStatusSearching,
      ChatStep.writing => l10n.chatStatusWriting,
      ChatStep.indexEmpty => l10n.chatStatusIndexEmpty,
      ChatStep.documentLong => l10n.chatStatusDocumentLong,
      null => status.message,
    };

/// The translated reason a chat answer failed.
String chatFailureText(AppLocalizations l10n, Object? failure) =>
    switch (failure) {
      ChatNotConfiguredError() => l10n.chatErrorNotConfigured,
      ConflictError(code: chatAiDisabledCode) => l10n.accessChatDisabled,
      ConflictError() => l10n.chatErrorDisabled,
      ChatStreamError(reason: ChatErrorReason.generating) =>
        l10n.chatErrorGenerating,
      ChatStreamError(reason: ChatErrorReason.noContent) =>
        l10n.chatErrorNoContent,
      ChatStreamError(reason: ChatErrorReason.documentUnavailable) =>
        l10n.chatErrorDocumentUnavailable,
      ChatStreamError(:final message) => l10n.chatErrorAnswer(message),
      ChatInterrupted() => l10n.chatErrorInterrupted,
      NotFoundError() => l10n.chatErrorDocumentUnavailable,
      _ => errorText(l10n, failure),
    };
