import '../../../core/instance/instance_error.dart';
import '../../../core/instance/instance_error_text.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../data/chat_event.dart';
import '../data/chat_message.dart';
import '../data/paperless_ngx/paperless_ngx_chat_parser.dart';

/// Classifies a Document Chat stream error from the Instance.
///
/// The Instance reports a Document it cannot find with the status code of
/// Paperless-ngx in its text, such as "Request failed (404)". Co-located
/// with [chatFailureText] so the error classification and user-facing
/// message stay in sync.
Object classifyDocumentChatFailure(ChatStreamError error) =>
    RegExp(r'\b404\b').hasMatch(error.message) ? const NotFoundError() : error;

/// Translates known English status messages sent by the Instance; unknown
/// messages are shown as received so newer Instance versions keep working.
String chatStatusText(AppLocalizations l10n, String message) => switch (message
    .trim()) {
  'Understanding the question…' ||
  'Understanding the question...' => l10n.chatStatusUnderstanding,
  'Searching documents…' ||
  'Searching documents...' => l10n.chatStatusSearching,
  'Writing answer…' || 'Writing answer...' => l10n.chatStatusWriting,
  'The search index is still empty – indexing has started, please try again in a moment.' =>
    l10n.chatStatusIndexEmpty,
  'The document is long – using the most relevant passages.' =>
    l10n.chatStatusDocumentLong,
  _ => message,
};

/// The translated reason a chat answer failed.
String chatFailureText(AppLocalizations l10n, Object? failure) =>
    switch (failure) {
      ConflictError(code: 'not_configured') => l10n.chatErrorNotConfigured,
      ConflictError(code: chatAiDisabledCode) => l10n.accessChatDisabled,
      ConflictError() => l10n.chatErrorDisabled,
      ChatStreamError(message: paperlessNgxChatFailed) =>
        l10n.chatErrorGenerating,
      ChatStreamError(message: paperlessNgxChatNoContent) =>
        l10n.chatErrorNoContent,
      ChatStreamError(:final message) => l10n.chatErrorAnswer(message),
      ChatInterrupted() => l10n.chatErrorInterrupted,
      NotFoundError() => l10n.chatErrorDocumentUnavailable,
      _ => errorText(l10n, failure),
    };
