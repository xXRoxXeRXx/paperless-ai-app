part of '../fake_instance.dart';

/// The bytes of Documents: thumbnails, files and ZIP downloads.
mixin _Downloads on _FakeInstanceBase, _Documents {
  /// Bytes `GET /api/documents/download` streams when [zipDownloadStream] is
  /// null. Defaults to a valid empty ZIP archive (22-byte EOCD record).
  Uint8List zipDownloadBytes = Uint8List.fromList(const [
    0x50,
    0x4B,
    0x05,
    0x06,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ]);

  /// Suggested filename sent in `Content-Disposition` for ZIP downloads.
  String zipDownloadFileName = 'documents-2026-12-01.zip';

  /// When set, `GET /api/documents/download` streams whatever chunks the test
  /// adds here, and ends when the test closes it.
  StreamController<Uint8List>? zipDownloadStream;

  /// How many ZIP download streams the app cancelled before completion.
  int zipDownloadCancellations = 0;

  ResponseBody _zipStream(Stream<Uint8List> chunks) {
    var ended = false;
    late final StreamController<Uint8List> out;
    out = StreamController<Uint8List>(
      onListen: () {
        final subscription = chunks.listen(
          out.add,
          onError: (Object error, StackTrace stack) {
            ended = true;
            out.addError(error, stack);
          },
          onDone: () {
            ended = true;
            out.close();
          },
        );
        out.onCancel = () {
          if (!ended) zipDownloadCancellations++;
          return subscription.cancel();
        };
      },
    );
    return ResponseBody(
      out.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/zip'],
        'content-disposition': ['attachment; filename="$zipDownloadFileName"'],
        'cache-control': ['no-store'],
      },
    );
  }
}

final _downloadRoutes = [
  _Route('GET', r'/api/documents/download', 'read', (fake, options, _) {
    final idsParam = options.uri.queryParameters['ids'];
    if (idsParam == null || idsParam.isEmpty) {
      return _json(400, {
        'error': 'Choose the documents: ids, or the filters of the list',
      });
    }
    final ids = idsParam.split(',').toSet();
    if (ids.length > 1000) {
      return _json(400, {
        'error': 'At most 1000 documents can be downloaded at once',
      });
    }
    final source =
        fake.zipDownloadStream?.stream ??
        Stream<Uint8List>.value(fake.zipDownloadBytes);
    return fake._zipStream(source);
  }),
  _Route('GET', r'/api/documents/(\d+)/thumb', 'read', (fake, options, m) {
    final id = int.parse(m.group(1)!);
    final document = fake._document(id);
    if (document == null || !document.hasThumbnail) {
      return _json(404, {'error': 'Document not found'});
    }
    return ResponseBody.fromBytes(
      FakeInstance.thumbnailBytes(id),
      200,
      headers: {
        Headers.contentTypeHeader: ['image/png'],
        'cache-control': ['private, max-age=3600'],
      },
    );
  }),
  _Route('GET', r'/api/documents/(\d+)/file', 'read', (fake, options, m) {
    final document = fake._document(int.parse(m.group(1)!));
    if (document == null) {
      return _json(404, {'error': 'Document not found'});
    }
    return ResponseBody.fromBytes(
      (options.uri.queryParameters['original'] == 'true'
              ? fake.originals[document.id]
              : null) ??
          fake.files[document.id] ??
          FakeInstance.fileBytes(document),
      200,
      headers: {
        Headers.contentTypeHeader: [document.mimeType],
        'content-disposition': [
          'inline; filename="${document.originalFileName}"',
        ],
        'cache-control': ['private, max-age=300'],
      },
    );
  }),
];
