import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../l10n/generated/app_localizations.dart';
import '../clock/day_range.dart';
import '../instance/client_certificate.dart';

/// A range of days such as `May 1, 2026 – Sep 30, 2026`, in the app's
/// language; an open end shows as `…`.
String formatDayRange(BuildContext context, DayRange range) {
  final format = DateFormat.yMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  );
  String day(DateTime? d) => d == null ? '…' : format.format(d);
  return '${day(range.from)} – ${day(range.to)}';
}

/// A Document's created date (in the app's language) and correspondent,
/// such as `Oct 3, 2026 · ACME`; empty when neither is known.
String documentDateLine(
  BuildContext context,
  DateTime? created,
  String? correspondent,
) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  return [
    if (created != null) DateFormat.yMMMd(locale).format(created),
    ?correspondent,
  ].join(' · ');
}

/// How long [certificate] is valid at [now], in the app's language: `Valid
/// until Oct 3, 2027`, or `Expired on …` once it is not.
String clientCertificateValidity(
  BuildContext context,
  ClientCertificate certificate,
  DateTime now,
) {
  final l10n = AppLocalizations.of(context);
  final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
      .format(certificate.expires.toLocal());
  return certificate.isExpiredAt(now)
      ? l10n.clientCertificateExpired(date)
      : l10n.clientCertificateValidUntil(date);
}
