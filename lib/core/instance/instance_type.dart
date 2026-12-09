/// Which software an Instance runs. Stored on each Account; decides which
/// client and which repository implementations the app uses for it.
enum InstanceType {
  /// A Paperless-AI server, in Built-in Archive or Companion Mode.
  paperlessAi,

  /// A Paperless-ngx server, connected to directly.
  paperlessNgx;

  /// The Instance Type stored as [name]; Paperless-AI for anything else,
  /// so Accounts stored before Instance Types existed load unchanged.
  static InstanceType fromName(Object? name) =>
      values.where((type) => type.name == name).firstOrNull ?? paperlessAi;
}
