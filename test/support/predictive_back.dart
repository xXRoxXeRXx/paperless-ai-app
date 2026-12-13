import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android's predictive back gesture, as the engine reports it on the
/// `flutter/backgesture` channel: the swipe starts at the left edge, is
/// held halfway (where [whileHeld] looks at the preview), then either goes
/// through ([commit]) or is taken back.
///
/// Returns true when back reached the platform, which on Android closes the
/// app with its back-to-home animation.
Future<bool> predictiveBack(
  WidgetTester tester, {
  bool commit = true,
  Future<void> Function()? whileHeld,
}) async {
  var exited = false;
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemNavigator.pop') exited = true;
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<void> send(String method, [double? progress]) =>
      messenger.handlePlatformMessage(
        SystemChannels.backGesture.name,
        SystemChannels.backGesture.codec.encodeMethodCall(
          MethodCall(
            method,
            progress == null
                ? null
                : <String, Object?>{
                    'touchOffset': <double>[5, 300],
                    'progress': progress,
                    'swipeEdge': 0,
                  },
          ),
        ),
        (_) {},
      );

  await send('startBackGesture', 0);
  await tester.pump();
  await send('updateBackGestureProgress', 0.5);
  await tester.pump();
  await whileHeld?.call();
  await send(commit ? 'commitBackGesture' : 'cancelBackGesture');
  await tester.pumpAndSettle();
  messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  return exited;
}
