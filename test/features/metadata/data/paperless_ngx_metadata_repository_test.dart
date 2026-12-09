import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/core/instance/paperless_ngx_client.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';
import 'package:paperless_ai/features/metadata/data/paperless_ngx/paperless_ngx_metadata_repository.dart';

import '../../../support/fake_ngx_instance.dart';

void main() {
  late FakeNgxInstance ngx;

  MetadataRepository repository() => PaperlessNgxMetadataRepository(
    PaperlessNgxClient(
      url: InstanceUrl.parse(FakeNgxInstance.baseUrl),
      token: FakeNgxInstance.validToken,
      httpAdapter: ngx,
    ),
  );

  setUp(() {
    ngx = FakeNgxInstance()
      ..tags = const [
        FakeNgxItem(id: 1, name: 'Finance', color: '#00ff00'),
        FakeNgxItem(id: 2, name: 'Tax', parent: 1),
        FakeNgxItem(id: 3, name: '2025', parent: 2),
        FakeNgxItem(id: 4, name: 'Locked', userCanChange: false),
      ]
      ..correspondents = const [FakeNgxItem(id: 5, name: 'ACME')]
      ..documentTypes = const [FakeNgxItem(id: 7, name: 'Bill')];
  });

  test('reads every kind, with object permission and child tags', () async {
    final tags = await repository().fetch(MetadataKind.tags);
    MetadataItem tag(int id) => tags.singleWhere((t) => t.id == id);

    expect(tag(1).childCount, 2, reason: 'child and grandchild');
    expect(tag(2).childCount, 1);
    expect(tag(3).childCount, 0);
    expect(tag(1).userCanChange, isTrue);
    expect(tag(4).userCanChange, isFalse);
    expect(
      (await repository().fetch(MetadataKind.documentTypes)).single.name,
      'Bill',
    );
  });

  for (final (kind, path) in const [
    (MetadataKind.tags, '/api/tags/'),
    (MetadataKind.correspondents, '/api/correspondents/'),
    (MetadataKind.documentTypes, '/api/document_types/'),
  ]) {
    group(kind.name, () {
      test('creates with Auto matching', () async {
        final item = await repository().create(kind, name: '  New one ');
        expect(item.name, 'New one');
        expect(ngx.created[path]!.single, {
          'name': 'New one',
          'matching_algorithm': 6,
        });
      });

      test('renames', () async {
        final id = (await repository().fetch(kind)).first.id;
        await repository().update(kind, id, name: 'Renamed');
        expect(ngx.patched[path]!.single, {'name': 'Renamed'});
        expect(
          (await repository().fetch(kind)).map((i) => i.name),
          contains('Renamed'),
        );
      });

      test('deletes', () async {
        final items = [
          for (final i in await repository().fetch(kind))
            if (i.userCanChange ?? true) i,
        ];
        await repository().delete(kind, items.last.id);
        final request = ngx.requests.lastWhere((r) => r.method == 'DELETE');
        expect(request.uri.path, '$path${items.last.id}/');
        expect(
          (await repository().fetch(kind)).map((i) => i.id),
          isNot(contains(items.last.id)),
        );
      });

      test('a name that exists already is its own error', () async {
        final existing = (await repository().fetch(kind)).first.name;
        await expectLater(
          repository().create(kind, name: existing),
          throwsA(isA<NameAlreadyExistsError>()),
        );
      });
    });
  }

  test('a tag gets its colour; clearing it is not sent', () async {
    await repository().create(
      MetadataKind.tags,
      name: 'Red',
      colorHex: '#ff0000',
    );
    expect(ngx.created['/api/tags/']!.single['color'], '#ff0000');

    await repository().update(
      MetadataKind.tags,
      1,
      name: 'Finance',
      colorHex: '#0000ff',
    );
    await repository().update(
      MetadataKind.tags,
      1,
      name: 'Finance',
      clearColor: true,
    );
    expect(ngx.patched['/api/tags/'], [
      {'name': 'Finance', 'color': '#0000ff'},
      {'name': 'Finance'},
    ]);
  });

  test('renaming to a name in use is its own error', () async {
    await expectLater(
      repository().update(MetadataKind.tags, 1, name: 'Tax'),
      throwsA(isA<NameAlreadyExistsError>()),
    );
  });

  test('deleting a tag deletes its child tags', () async {
    await repository().delete(MetadataKind.tags, 1);
    expect(ngx.tags.map((t) => t.id), [4]);
  });

  test('an item the user may not change is refused', () async {
    await expectLater(
      repository().update(MetadataKind.tags, 4, name: 'Open'),
      throwsA(isA<ForbiddenError>()),
    );
  });
}
