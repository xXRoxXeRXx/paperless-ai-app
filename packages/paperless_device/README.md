# paperless_device

The app's own Android device channels, as a local plugin so that Flutter
registers them in every engine: the app's and the background one WorkManager
starts for Watched Folders. The Dart side lives in the app (`lib/core/`).

| Channel | Dart side |
| --- | --- |
| `paperless_ai/folder_access` | `lib/core/upload/folder_access.dart` |
| `paperless_ai/device_state` | `lib/core/background/device_state.dart` |
| `paperless_ai/trust_store` | `lib/core/instance/device_trust_store.dart` |
