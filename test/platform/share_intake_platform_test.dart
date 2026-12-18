import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_ai/core/upload/share_intake.dart';

const _kotlin = 'android/app/src/main/kotlin/io/github/xxroxxerxx/paperless_ai';

String _read(String name) => File('$_kotlin/$name').readAsStringSync();

void main() {
  final activity = _read('MainActivity.kt');
  final intake = _read('SharedFileIntake.kt');

  test('Android takes share intents before receive_sharing_intent reads '
      'them', () {
    // The plugin reads the intent while the engine attaches (in
    // super.onCreate) and on each new intent, so the app must come first.
    expect(
      activity,
      matches(
        RegExp(
          r'override fun onCreate\(savedInstanceState: Bundle\?\) \{\s*'
          r'(?://[^\n]*\s*)*'
          r'SharedFileIntake\.start\(this\)\s*'
          r'(?://[^\n]*\s*)*'
          r'SharedFileIntake\.take\(this, intent, shares, '
          r'fresh = savedInstanceState == null\)\s*'
          r'super\.onCreate\(savedInstanceState\)',
        ),
      ),
    );
    expect(
      activity,
      matches(
        RegExp(
          r'override fun onNewIntent\(intent: Intent\) \{\s*'
          r'SharedFileIntake\.take\(this, intent, shares, fresh = true\)\s*'
          r'super\.onNewIntent\(intent\)',
        ),
      ),
    );
    expect(
      activity,
      contains('shares.register(flutterEngine.dartExecutor.binaryMessenger)'),
    );
    // Each activity hands its batches to its own engine and passes on what
    // it could not deliver when it goes.
    expect(
      activity,
      contains('private val shares = SharedFileIntake.Receiver()'),
    );
    expect(
      activity,
      matches(RegExp(r'override fun onDestroy\(\) \{\s*shares\.dispose\(\)')),
    );
  });

  test('the Android share folder and channel match on both sides', () {
    expect(intake, contains('const val FOLDER = "$androidShareFolder"'));
    expect(intake, contains('const val CHANNEL = "paperless_ai/shared_files"'));
    expect(
      File('lib/core/upload/share_intake.dart').readAsStringSync(),
      contains("EventChannel('paperless_ai/shared_files')"),
    );
  });

  test('Android refuses file URIs and the app\'s own providers, copies off '
      'the main thread and keeps only the last segment of a name', () {
    // The guards GHSA-626p-fpm4-c2xp depends on; see SharedFileNameTest
    // for the name itself.
    expect(
      intake,
      contains(
        'if (!uri.scheme.equals("content", ignoreCase = true)) '
        'return null',
      ),
    );
    expect(intake, contains('if (isOwnProvider(context, uri)) return null'));
    expect(intake, contains('resolveContentProvider(authority, 0)'));
    // An intent seen again (from Recents, after the process was killed) is
    // neutralised for the plugin but not copied a second time.
    expect(
      intake,
      matches(
        RegExp(
          r'intent\.action = TAKEN\s*'
          r'val fromHistory = intent\.flags and '
          r'Intent\.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0\s*'
          r'if \(!fresh \|\| fromHistory\) return',
        ),
      ),
    );
    // `0@<authority>` would slip past that lookup.
    expect(intake, contains("if ('@' in authority) return true"));
    expect(intake, contains('io.execute {'));
    // A provider that hangs or never ends holds up no other share and
    // cannot fill the storage; old copies go when the app starts.
    expect(intake, contains('Executors.newCachedThreadPool()'));
    expect(intake, contains('Semaphore(MAX_PARALLEL_COPIES)'));
    expect(intake, contains('const val MAX_PARALLEL_COPIES = 4'));
    expect(intake, contains('const val MAX_FILES = 200'));
    expect(intake, contains('const val DEADLINE_MILLIS = 15L * 60 * 1000'));
    expect(intake, contains('authority in stalledProviders) return null'));
    // getType runs inside the guarded copy, not on the batch's thread.
    expect(intake, contains('val type = typeOf(context, uri, null)'));
    expect(intake, contains('const val STALL_MILLIS = 60_000L'));
    expect(intake, contains('const val MAX_FILE_BYTES = 512L * 1024 * 1024'));
    expect(intake, contains('const val MIN_FREE_BYTES = 200L * 1024 * 1024'));
    expect(intake, contains('copyBounded('));
    expect(
      intake,
      contains(
        'awaitUnlessStalled(future, progress, STALL_MILLIS, DEADLINE_MILLIS)',
      ),
    );
    // Typed extras only from Android 14 (b/232589966); a malformed one is
    // reported as skipped instead of ending the app.
    expect(intake, contains('Build.VERSION_CODES.UPSIDE_DOWN_CAKE'));
    expect(intake, isNot(contains('Build.VERSION_CODES.TIRAMISU')));
    expect(
      intake,
      contains('// A malformed parcel, say (BadParcelableException).'),
    );
    expect(intake, isNot(contains('copyTo(')));
    expect(intake, contains('safeSharedFileName(reported)'));
    expect(intake, contains('if (!isInside(file, target)) return null'));
  });
}
