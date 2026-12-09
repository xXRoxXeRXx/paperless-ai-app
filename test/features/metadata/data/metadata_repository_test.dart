import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/features/metadata/data/paperless_ai/paperless_ai_metadata_repository.dart';
import 'package:paperless_ai/core/instance/instance_client.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_url.dart';
import 'package:paperless_ai/features/metadata/data/metadata_repository.dart';

import '../../../support/fake_instance.dart';

void main() {
  late FakeInstance instance;
  late MetadataRepository repository;

  setUp(() {
    instance = FakeInstance()
      ..tags = const [
        FakeMetadataItem(
          5,
          'Invoice',
          documentCount: 3,
          libraryId: 1,
          color: '#a6cee3',
        ),
        FakeMetadataItem(
          7,
          'Tax',
          documentCount: 1,
          libraryId: 3,
          color: '#1f78b4',
        ),
      ]
      ..correspondents = const [
        FakeMetadataItem(3, 'ACME Corp', documentCount: 4, libraryId: 1),
      ]
      ..documentTypes = const [
        FakeMetadataItem(1, 'Bill', documentCount: 2, libraryId: 1),
      ];
    repository = PaperlessAiMetadataRepository(
      InstanceClient(
        url: InstanceUrl.parse(FakeInstance.baseUrl),
        apiKey: FakeInstance.validKey,
        httpAdapter: instance,
      ),
    );
  });

  test('colorToHex formats opaque colors as lowercase #rrggbb', () {
    expect(colorToHex(const Color(0xFFA6CEE3)), '#a6cee3');
    expect(colorToHex(const Color(0xFF0008FF)), '#0008ff');
  });

  test('fetch loads each metadata kind', () async {
    final allTags = await repository.fetch(MetadataKind.tags);
    expect(allTags.map((i) => i.name), ['Invoice', 'Tax']);
    expect(allTags.first.documentCount, 3);
    expect(allTags.first.color, const Color(0xFFA6CEE3));

    final correspondents = await repository.fetch(MetadataKind.correspondents);
    expect(correspondents.map((i) => i.name), ['ACME Corp']);

    final types = await repository.fetch(MetadataKind.documentTypes);
    expect(types.map((i) => i.name), ['Bill']);
  });

  test('create posts trimmed name, libraryId, and color for tags', () async {
    final created = await repository.create(
      MetadataKind.tags,
      name: '  Receipt  ',
      libraryId: 1,
      colorHex: '#ff5500',
    );

    expect(created.name, 'Receipt');
    expect(created.libraryId, 1);
    expect(created.color, const Color(0xFFFF5500));

    final sent = instance.requests.last;
    expect(sent.method, 'POST');
    expect(sent.uri.path, '/api/tags');
    expect(sent.data, {'name': 'Receipt', 'libraryId': 1, 'color': '#ff5500'});
  });

  test('create rejects duplicate names with BadRequestError', () async {
    await expectLater(
      repository.create(MetadataKind.tags, name: 'Invoice', libraryId: 1),
      throwsA(isA<BadRequestError>()),
    );
  });

  test('update patches name and tag color or clears color', () async {
    await repository.update(
      MetadataKind.tags,
      5,
      name: 'Invoices',
      colorHex: '#123456',
    );
    expect(instance.tags.firstWhere((t) => t.id == 5).name, 'Invoices');
    expect(instance.tags.firstWhere((t) => t.id == 5).color, '#123456');

    await repository.update(
      MetadataKind.tags,
      5,
      name: 'Invoices',
      clearColor: true,
    );
    expect(instance.tags.firstWhere((t) => t.id == 5).color, isNull);
  });

  test('delete removes the item on the Instance', () async {
    await repository.delete(MetadataKind.correspondents, 3);

    expect(instance.correspondents, isEmpty);
    expect(instance.requests.last.method, 'DELETE');
    expect(instance.requests.last.uri.path, '/api/correspondents/3');
  });

  test(
    'write operations fail with MissingScopeError without metadata scope',
    () async {
      instance.keys[FakeInstance.validKey] = const FakeApiKey(scopes: {'read'});

      await expectLater(
        repository.create(MetadataKind.documentTypes, name: 'Contract'),
        throwsA(isA<MissingScopeError>()),
      );
    },
  );
}
