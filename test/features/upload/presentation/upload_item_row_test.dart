import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/core/instance/instance_error_text.dart';
import 'package:paperless_ai/core/theme/app_theme.dart';
import 'package:paperless_ai/core/upload/upload_queue_store.dart';
import 'package:paperless_ai/core/widgets/app_progress_bar.dart';
import 'package:paperless_ai/features/upload/presentation/upload_controller.dart';
import 'package:paperless_ai/features/upload/presentation/upload_item_row.dart';
import 'package:paperless_ai/l10n/generated/app_localizations.dart';

/// An upload queue that does nothing, so a row can be shown on its own.
class _IdleUploads extends UploadController {
  _IdleUploads(this._held);

  final Set<String> _held;

  @override
  UploadQueueState build() => UploadQueueState(heldForUnmetered: _held);
}

final _request = UploadRequest(
  file: UploadFile.fromBytes(
    Uint8List.fromList(utf8.encode('%PDF')),
    name: 'Scan.pdf',
  ),
  idempotencyKey: 'key',
);

void main() {
  Future<void> pumpRow(
    WidgetTester tester,
    UploadPhase phase, {
    UploadOrigin? origin,
    Set<String> held = const {},
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [
        uploadControllerProvider.overrideWith(() => _IdleUploads(held)),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: UploadItemRow(
            item: UploadItem(
              id: 'u1',
              fileName: 'Scan.pdf',
              createdAt: DateTime(2026, 12, 6),
              phase: phase,
              origin: origin,
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('a file being sent shows how much was sent', (tester) async {
    await pumpRow(tester, SendingPhase(_request, progress: 0.42));

    expect(find.text('Uploading… 42%'), findsOneWidget);
    expect(
      tester.widget<AppProgressBar>(find.byType(AppProgressBar)).value,
      0.42,
    );
  });

  testWidgets('a waiting file held for an unmetered network says so', (
    tester,
  ) async {
    await pumpRow(tester, WaitingPhase(_request), held: {'u1'});
    expect(find.text('Waiting for Wi-Fi…'), findsOneWidget);
  });

  testWidgets('a waiting file that is not held just waits', (tester) async {
    await pumpRow(tester, WaitingPhase(_request), held: {'other'});
    expect(find.text('Waiting…'), findsOneWidget);
  });

  testWidgets('a file from a Watched Folder names the folder', (tester) async {
    await pumpRow(
      tester,
      WaitingPhase(_request),
      origin: const UploadOrigin(
        folderId: 'f1',
        folderName: 'Scans',
        sha256: 'abc',
      ),
    );

    expect(find.text('From Scans'), findsOneWidget);
    expect(find.text('Scan.pdf'), findsOneWidget);
  });

  testWidgets('a file the user chose names no folder', (tester) async {
    await pumpRow(tester, WaitingPhase(_request));

    expect(find.textContaining('From '), findsNothing);
  });

  testWidgets('a waiting file shows no progress', (tester) async {
    await pumpRow(tester, WaitingPhase(_request));

    expect(find.byType(AppProgressBar), findsNothing);
  });

  testWidgets('a rejected file says why, when the Instance said', (
    tester,
  ) async {
    await pumpRow(tester, const RejectedPhase('Unsupported type'));

    expect(
      find.text('Rejected by the Instance: Unsupported type'),
      findsOneWidget,
    );
  });

  testWidgets('a failed file names the failure, else the Instance reason', (
    tester,
  ) async {
    await pumpRow(tester, SendFailedPhase(request: _request, reason: 'Full'));
    expect(find.text('Upload failed: Full'), findsOneWidget);

    await pumpRow(
      tester,
      SendFailedPhase(request: _request, error: const UnreachableError()),
    );
    expect(
      find.text(
        errorText(
          lookupAppLocalizations(const Locale('en')),
          const UnreachableError(),
        ),
      ),
      findsOneWidget,
    );
  });
}
