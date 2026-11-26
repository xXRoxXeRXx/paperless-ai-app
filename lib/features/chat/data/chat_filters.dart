import 'package:flutter/foundation.dart';

import '../../documents/data/document_query.dart';

const Object _unset = Object();

/// What an Archive Chat question is narrowed to: Documents created within
/// a range of days, from one correspondent and of one document type. The
/// Instance matches correspondent and document type by name, so these are
/// names from its list of valid filter values ([ChatFilterOptions]).
@immutable
class ChatFilters {
  const ChatFilters({
    this.created = DayRange.any,
    this.correspondent,
    this.documentType,
  });

  /// No filter: the question covers every Document the API Key may read.
  static const none = ChatFilters();

  final DayRange created;
  final String? correspondent;
  final String? documentType;

  bool get isEmpty =>
      created.isAny && correspondent == null && documentType == null;

  /// Pass [correspondent] or [documentType] as null to drop that filter.
  ChatFilters copyWith({
    DayRange? created,
    Object? correspondent = _unset,
    Object? documentType = _unset,
  }) => ChatFilters(
    created: created ?? this.created,
    correspondent: identical(correspondent, _unset)
        ? this.correspondent
        : correspondent as String?,
    documentType: identical(documentType, _unset)
        ? this.documentType
        : documentType as String?,
  );

  /// The `filters` object of `POST /api/rag/chat`, with only the set
  /// filters.
  Map<String, Object?> toJson() => {
    if (created.from case final from?) 'from': DayRange.format(from),
    if (created.to case final to?) 'to': DayRange.format(to),
    'correspondent': ?correspondent,
    'documentType': ?documentType,
  };

  @override
  bool operator ==(Object other) =>
      other is ChatFilters &&
      other.created == created &&
      other.correspondent == correspondent &&
      other.documentType == documentType;

  @override
  int get hashCode => Object.hash(created, correspondent, documentType);
}

/// The values the Instance accepts as Archive Chat filters
/// (`GET /api/rag/filters`), limited to the Libraries the API Key may
/// read. There are no date bounds: any range of days is valid.
@immutable
class ChatFilterOptions {
  const ChatFilterOptions({
    this.correspondents = const [],
    this.documentTypes = const [],
  });

  final List<String> correspondents;
  final List<String> documentTypes;

  /// Reads the Instance's answer, skipping anything that is not a name.
  static ChatFilterOptions parse(Object? json) {
    List<String> names(Object? list) => [
      if (list is List)
        for (final name in list)
          if (name is String && name.isNotEmpty) name,
    ];
    return json is Map
        ? ChatFilterOptions(
            correspondents: names(json['correspondents']),
            documentTypes: names(json['documentTypes']),
          )
        : const ChatFilterOptions();
  }
}
