part of '../fake_instance.dart';

/// One result of the semantic search `POST /api/rag/search` of a
/// [FakeInstance] (a `RagSource`). Names, not ids, like the real server.
class FakeSemanticSource {
  const FakeSemanticSource(
    this.documentId, {
    required this.title,
    required this.score,
    this.snippet = '',
    this.correspondent,
    this.documentType,
    this.created = '2026-10-03',
    this.tags = const [],
    this.page,
  });

  final int documentId;
  final String title;

  /// Relevance; higher is more relevant.
  final double score;
  final String snippet;
  final String? correspondent;
  final String? documentType;
  final String? created;
  final List<String> tags;
  final int? page;
}

/// Builds the server-sent event text a [FakeInstance] chat streams, in the
/// Instance's framing: one `data:` line per event and a blank line.
abstract final class FakeSse {
  static String event(Map<String, Object?> event) =>
      'data: ${jsonEncode(event)}\n\n';

  static String status(String message) =>
      event({'type': 'status', 'message': message});

  static String delta(String text) => event({'type': 'delta', 'text': text});

  static String done() => event({
    'type': 'done',
    'usage': {'promptTokens': 80, 'completionTokens': 8, 'totalTokens': 88},
    'model': 'test-model',
  });

  static String error(String message) =>
      event({'type': 'error', 'message': message});

  /// The keep-alive comment the Instance sends about every 15 seconds.
  static const ping = ': ping\n\n';

  /// A `sources` event; each Source's marker is its position, from 1.
  static String sources(List<FakeSemanticSource> sources) => event({
    'type': 'sources',
    'sources': [
      for (final (i, s) in sources.indexed)
        {
          'n': i + 1,
          'documentId': s.documentId,
          'title': s.title,
          'correspondent': s.correspondent,
          'documentType': s.documentType,
          'created': s.created,
          'tags': s.tags,
          'snippet': s.snippet,
          'score': s.score,
          'page': ?s.page,
          'url': '${FakeInstance.baseUrl}/documents/${s.documentId}',
        },
    ],
  });
}

/// Semantic search, Archive Chat and Document Chat.
mixin _Chat on _FakeInstanceBase, _Documents {
  /// The passages `POST /api/rag/search` finds for any query. Answered
  /// most relevant (highest [FakeSemanticSource.score]) first, like the
  /// real Instance, whatever order they have here.
  List<FakeSemanticSource> semanticSources = const [];

  /// What `POST /api/rag/chat` streams after its checks: raw server-sent
  /// event text, one network chunk per entry (build entries with [FakeSse]).
  /// The stream closes after the last chunk. Ignored while [chatStream] is
  /// set.
  List<String> chatChunks = [
    FakeSse.status('Searching documents…'),
    FakeSse.sources(const []),
    FakeSse.delta('No Document mentions that.'),
    FakeSse.done(),
  ];

  /// When set, `POST /api/rag/chat` streams whatever the test adds here,
  /// and ends when the test closes it. Lets a test check the screen in the
  /// middle of an answer.
  StreamController<String>? chatStream;

  /// What `POST /api/chat/document/:id` streams for a Document that
  /// exists, one network chunk per entry. Document Chat sends no Sources.
  /// Ignored while [chatStream] is set.
  List<String> documentChatChunks = [
    FakeSse.delta('The Document does not say.'),
    FakeSse.done(),
  ];

  /// False makes `POST /api/rag/chat` answer 409 `not_configured`, like an
  /// Instance without an AI provider. Document Chat reports it as an error
  /// event inside the stream instead, as the Instance does.
  bool aiConfigured = true;

  /// How many chat streams the app closed before they ended (stop button).
  int chatCancellations = 0;

  /// The correspondent names `GET /api/rag/filters` offers for Archive
  /// Chat filters.
  List<String> chatFilterCorrespondents = ['City Power', 'City Water'];

  /// The document type names `GET /api/rag/filters` offers.
  List<String> chatFilterDocumentTypes = ['Bill', 'Contract'];

  /// A `text/event-stream` answer carrying [chunks]. Counts it in
  /// [chatCancellations] when the app closes it early.
  ResponseBody _eventStream(Stream<String> chunks) {
    var ended = false;
    late final StreamController<Uint8List> out;
    out = StreamController<Uint8List>(
      onListen: () {
        final subscription = chunks.listen(
          (chunk) => out.add(Uint8List.fromList(utf8.encode(chunk))),
          // A connection that breaks while streaming.
          onError: out.addError,
          onDone: () {
            ended = true;
            out.close();
          },
        );
        out.onCancel = () {
          if (!ended) chatCancellations++;
          return subscription.cancel();
        };
      },
    );
    return ResponseBody(
      out.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream; charset=utf-8'],
        'cache-control': ['no-cache, no-transform'],
      },
    );
  }
}

final _chatRoutes = [
  _Route('POST', r'/api/rag/search', 'chat', (fake, options, _) {
    final body = options.data;
    final hasQuery = body is Map && body['query'] is String;
    if (!hasQuery) {
      return _json(400, {'error': 'Invalid request: body/query Required'});
    }
    if (!fake.ragEnabled) {
      return _json(409, {
        'error': 'The document chat (RAG) is disabled in the settings',
      });
    }
    final limit = switch (body['limit']) {
      final int n => n.clamp(1, 50),
      _ => 20,
    };
    final ranked = [...fake.semanticSources]
      ..sort((a, b) => b.score.compareTo(a.score));
    return _json(200, {
      'sources': [
        for (final (i, s) in ranked.take(limit).indexed)
          {
            'n': i + 1,
            'documentId': s.documentId,
            'title': s.title,
            'correspondent': s.correspondent,
            'documentType': s.documentType,
            'created': s.created,
            'tags': s.tags,
            'snippet': s.snippet,
            'score': s.score,
            'url': '${FakeInstance.baseUrl}/documents/${s.documentId}',
          },
      ],
      'mode': 'search',
      'tookMs': 7,
    });
  }),
  _Route('GET', r'/api/rag/filters', 'read', (fake, options, _) {
    return _json(200, {
      'correspondents': fake.chatFilterCorrespondents,
      'documentTypes': fake.chatFilterDocumentTypes,
    });
  }),
  _Route('POST', r'/api/rag/chat', 'chat', (fake, options, _) {
    final body = options.data;
    final question = body is Map ? body['question'] : null;
    final history = body is Map ? body['history'] : null;
    if (question is! String || question.isEmpty) {
      return _json(400, {'error': 'Invalid request: body/question Required'});
    }
    if (history is List && history.length > 50) {
      return _json(400, {'error': 'Invalid request: body/history Too big'});
    }
    if (!fake.ragEnabled) {
      return _json(409, {
        'error': 'The document chat (RAG) is disabled in the settings',
      });
    }
    if (!fake.aiConfigured) {
      return _json(409, {
        'error': 'No AI provider is configured',
        'code': 'not_configured',
      });
    }
    return fake._eventStream(
      fake.chatStream?.stream ?? Stream.fromIterable(fake.chatChunks),
    );
  }),
  // Like the Instance: no RAG check and no checks before the stream; a
  // missing Document or AI provider arrives as an error event.
  _Route('POST', r'/api/chat/document/(\d+)', 'chat', (fake, options, m) {
    final body = options.data;
    final message = body is Map ? body['message'] : null;
    final history = body is Map ? body['history'] : null;
    if (message is! String || message.isEmpty) {
      return _json(400, {'error': 'Invalid request: body/message Required'});
    }
    if (history is List && history.length > 50) {
      return _json(400, {'error': 'Invalid request: body/history Too big'});
    }
    if (!fake.aiConfigured) {
      return fake._eventStream(
        Stream.value(FakeSse.error('No AI provider is configured')),
      );
    }
    final id = int.parse(m.group(1)!);
    if (fake._document(id) == null) {
      return fake._eventStream(
        Stream.value(FakeSse.error('Request failed (404): Not found')),
      );
    }
    return fake._eventStream(
      fake.chatStream?.stream ?? Stream.fromIterable(fake.documentChatChunks),
    );
  }),
];
