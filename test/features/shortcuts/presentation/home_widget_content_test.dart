import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/capabilities/capabilities.dart';
import 'package:paperless_ai/core/connection/connection_controller.dart';
import 'package:paperless_ai/core/credentials/account.dart';
import 'package:paperless_ai/core/credentials/credentials.dart';
import 'package:paperless_ai/core/home_widget/home_widget.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/session_info.dart';
import 'package:paperless_ai/core/shortcuts/app_shortcuts.dart';
import 'package:paperless_ai/features/shortcuts/presentation/app_shortcuts_scope.dart';

import '../../../support/fake_instance.dart';

class _StubConnection extends ConnectionController {
  _StubConnection(this._status);

  final Future<ConnectionStatus> _status;

  @override
  Future<ConnectionStatus> build() => _status;
}

class _StubCapabilities extends CapabilitiesController {
  _StubCapabilities(this._capabilities);

  final Future<Capabilities?> Function() _capabilities;

  @override
  Future<Capabilities?> build() => _capabilities();
}

const _capabilities = Capabilities(
  archiveMode: ArchiveMode.builtIn,
  instanceVersion: '4.8.0',
  canRead: true,
  archiveChat: Access.available,
  documentChat: Access.available,
  upload: Access.available,
  hasLibraries: true,
  user: SessionUser(username: 'anna'),
);

final _connected = Connected(
  account: Account(
    id: 'a1',
    credentials: Credentials(
      url: InstanceUrl.parse(FakeInstance.baseUrl),
      apiKey: FakeInstance.validKey,
    ),
  ),
);

const _locale = Locale('en');

void main() {
  ProviderContainer container({
    required Future<ConnectionStatus> connection,
    Future<Capabilities?> Function()? capabilities,
  }) {
    final container = ProviderContainer(
      overrides: [
        connectionControllerProvider.overrideWith(
          () => _StubConnection(connection),
        ),
        capabilitiesProvider.overrideWith(
          () => _StubCapabilities(
            capabilities ?? () => Completer<Capabilities?>().future,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(homeWidgetContentProvider(_locale), (_, _) {});
    return container;
  }

  HomeWidgetContent? content(ProviderContainer container) =>
      container.read(homeWidgetContentProvider(_locale));

  group('homeWidgetContentProvider', () {
    test('is unknown before the connection is read', () {
      final c = container(connection: Completer<ConnectionStatus>().future);

      expect(content(c), isNull);
    });

    test('offers only "Open app" while disconnected', () async {
      final c = container(connection: Future.value(const Disconnected()));
      await c.read(connectionControllerProvider.future);

      expect(content(c)?.actions, isEmpty);
      expect(content(c)?.openAppTitle, isNotEmpty);
    });

    test('is unknown while the Capabilities are detected', () async {
      final c = container(connection: Future.value(_connected));
      await c.read(connectionControllerProvider.future);

      expect(content(c), isNull);
    });

    test('is unknown after detection failed, such as offline', () async {
      final c = container(
        connection: Future.value(_connected),
        capabilities: () async => throw StateError('offline'),
      );
      await c.read(connectionControllerProvider.future);
      await expectLater(c.read(capabilitiesProvider.future), throwsStateError);

      expect(c.read(capabilitiesProvider).detectionFailed, isTrue);
      expect(content(c), isNull);
    });

    test('shows the actions once the Capabilities are known', () async {
      final c = container(
        connection: Future.value(_connected),
        capabilities: () async => _capabilities,
      );
      await c.read(connectionControllerProvider.future);
      await c.read(capabilitiesProvider.future);

      expect(
        [for (final item in content(c)!.actions) item.shortcut],
        [
          AppShortcut.scanPaper,
          AppShortcut.uploadFile,
          AppShortcut.searchDocuments,
          AppShortcut.archiveChat,
        ],
      );
    });
  });
}
