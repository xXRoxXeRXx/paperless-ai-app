import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/documents/data/paperless_ngx/paperless_ngx_share_links_repository.dart';
import 'package:paperless_ai/features/documents/data/share_link.dart';
import 'package:paperless_ai/features/documents/data/share_links_repository.dart';

import '../../../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance ngx;
  final now = DateTime.utc(2026, 12, 10, 12);

  ShareLinksRepository repository() => PaperlessNgxShareLinksRepository(
    PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
    now: () => now,
  );

  setUp(() {
    ngx = FakeNgxInstance()
      ..shareLinkNow = now
      ..documents = [
        FakeNgxDocument(id: 1, title: 'Power bill'),
        FakeNgxDocument(id: 2, title: 'Rent'),
        FakeNgxDocument(id: 3, title: 'Locked', userCanChange: false),
      ]
      ..shareLinks = const [
        FakeNgxShareLink(
          id: 1,
          document: 1,
          slug: 'expired1',
          created: '2026-10-01T10:00:00Z',
          expiration: '2026-11-01T10:00:00Z',
        ),
        FakeNgxShareLink(
          id: 2,
          document: 1,
          slug: 'forever2',
          created: '2026-11-01T10:00:00Z',
          fileVersion: 'original',
        ),
        FakeNgxShareLink(
          id: 3,
          document: 2,
          slug: 'week3',
          created: '2026-12-01T10:00:00Z',
          expiration: '2026-12-31T10:00:00Z',
        ),
        FakeNgxShareLink(id: 4, document: 99, slug: 'hidden4'),
      ];
  });

  group('per Document', () {
    test('lists the links that still work, newest first', () async {
      final links = await repository().fetchShareLinks(1);

      expect(links.map((l) => l.id), [2]);
      final link = links.single;
      expect(link.documentId, 1);
      expect(link.url, '${FakeNgxInstance.baseUrl}/share/forever2');
      expect(link.createdAt, DateTime.utc(2026, 11, 1, 10));
      expect(link.expiresAt, isNull);
      expect(link.expired, isFalse);
      expect(link.fileVersion, ShareLinkFileVersion.original);
      expect(link.downloads, isNull);
      expect(link.lastAccessAt, isNull);
      expect(link.createdBy, isNull);
    });

    test('a Document the user may not change is refused', () async {
      await expectLater(
        repository().fetchShareLinks(3),
        throwsA(isA<ForbiddenError>()),
      );
    });
  });

  group('create', () {
    test('turns the expiry into a point in time', () async {
      final link = await repository().createShareLink(2, expiresInDays: 7);

      expect(ngx.requests.last.data, {
        'document': 2,
        'expiration': '2026-12-17T12:00:00.000Z',
        'file_version': 'archive',
      });
      expect(link.documentId, 2);
      expect(link.expiresAt, DateTime.utc(2026, 12, 17, 12));
      expect(link.url, startsWith('${FakeNgxInstance.baseUrl}/share/'));
    });

    test('until revoked sends no expiration', () async {
      await repository().createShareLink(
        2,
        fileVersion: ShareLinkFileVersion.original,
      );

      expect(ngx.requests.last.data, {
        'document': 2,
        'expiration': null,
        'file_version': 'original',
      });
    });
  });

  test('revokes a link', () async {
    await repository().revokeShareLink(3);

    expect(ngx.requests.last.method, 'DELETE');
    expect(ngx.requests.last.uri.path, '/api/share_links/3/');
    expect(ngx.shareLinks.map((l) => l.id), [1, 2, 4]);
  });

  group('overview', () {
    test('filters active and expired links on the device', () async {
      final active = await repository().fetchAllShareLinks(expired: false);
      final expired = await repository().fetchAllShareLinks(expired: true);

      expect(active.items.map((l) => l.id), [3, 2, 4]);
      expect(active.nextCursor, isNull);
      expect(expired.items.map((l) => l.id), [1]);
      expect(expired.items.single.expired, isTrue);
    });

    test('looks up the titles of the Documents in one request', () async {
      final page = await repository().fetchAllShareLinks(expired: false);

      expect(page.items.map((l) => l.documentTitle), [
        'Rent',
        'Power bill',
        null,
      ]);
      final lookup = ngx.requests.singleWhere(
        (r) => r.uri.path == '/api/documents/',
      );
      expect(lookup.uri.queryParameters['id__in']!.split(',').toSet(), {
        '1',
        '2',
        '99',
      });
    });

    test('3.x names the titles itself', () async {
      ngx.shareLinkTitles = true;
      ngx.shareLinks = ngx.shareLinks.where((l) => l.document != 99).toList();
      final page = await repository().fetchAllShareLinks(expired: false);

      expect(page.items.map((l) => l.documentTitle), ['Rent', 'Power bill']);
      expect(
        ngx.requests.where((r) => r.uri.path == '/api/documents/'),
        isEmpty,
      );
    });
  });
}
