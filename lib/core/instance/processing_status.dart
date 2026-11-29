/// Processing Status of a Document on the Instance.
enum ProcessingStatus {
  processed,
  failed,
  skipped;

  static ProcessingStatus? tryParse(Object? value) => switch (value) {
    'processed' => processed,
    'failed' => failed,
    'skipped' => skipped,
    _ => null,
  };
}
