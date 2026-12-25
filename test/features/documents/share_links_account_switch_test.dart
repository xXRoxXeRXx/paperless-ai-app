import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/connection/account_work.dart';
import 'package:paperless_ai/features/documents/data/share_link.dart';
import 'package:paperless_ai/features/documents/presentation/share_links_controller.dart';
import 'package:paperless_ai/features/documents/presentation/share_links_overview_controller.dart';

import '../../support/account_switch.dart';
import '../../support/fake_instance.dart';

void main() {
  const links = <Map<String, Object?>>[
    {
      'id': 7,
      'documentId': 1,
      'url': 'https://fake.instance/share/link7',
      'createdAt': 1732800000000,
      'createdBy': 'anna',
      'expiresAt': null,
      'expired': false,
      'fileVersion': 'archive',
      'downloads': 0,
      'lastAccessAt': null,
    },
  ];
  final overview = shareLinksOverviewProvider(ShareLinksFilter.active);
  late AccountSwitchTest device;

  setUp(() async {
    device = await AccountSwitchTest.start(
      FakeInstance()
        ..shareLinks = true
        ..shareLinkList = true
        ..documents = const [FakeDocument(1)]
        ..shareLinkRecords = links,
    );
    device
      ..show(shareLinksProvider(1))
      ..show(overview);
    await device.settle();
  });

  ShareLinksController controller() =>
      device.container.read(shareLinksProvider(1).notifier);

  Future<void> switchToBob() async {
    await pumpEventQueue();
    device.instance.shareLinkRecords = links;
    await device.switchTo('b2');
  }

  void expectBobUntouched() {
    expect(
      device.container.read(shareLinksProvider(1)).value!.map((l) => l.id),
      [7],
    );
    expect(device.container.read(overview).value!.items.map((l) => l.id), [7]);
  }

  Future<void> create() => controller().create(
    expiry: ShareLinkExpiry.oneDay,
    fileVersion: ShareLinkFileVersion.archive,
  );
  Future<void> revokeInOverview() => device.container
      .read(overview.notifier)
      .revoke(device.container.read(overview).value!.items.single);

  final changes = <String, (String, String, Future<void> Function())>{
    'creating': ('POST', '/api/documents/1/share-links', create),
    'revoking': ('DELETE', '/api/share-links/7', () => controller().revoke(7)),
    'revoking in the overview': (
      'DELETE',
      '/api/share-links/7',
      revokeInOverview,
    ),
  };
  for (final MapEntry(key: name, value: (method, path, run))
      in changes.entries) {
    test('$name a Share Link answered after the switch leaves the other '
        'Account as it is', () async {
      final answer = device.hold(method, path);
      final pending = run();
      await switchToBob();
      await device.expectNothingLoaded(() async {
        answer.complete();
        await pending;
      });
      expectBobUntouched();
    });

    test('$name a Share Link cut off by the switch is no ordinary '
        'error', () async {
      final answer = device.hold(method, path);
      final pending = expectLater(run(), throwsA(isA<AccountChanged>()));
      await switchToBob();
      await device.expectNothingLoaded(() async {
        answer.completeError(closedConnection());
        await pending;
      });
      expectBobUntouched();
    });
  }
}
