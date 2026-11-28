# Keep Google ML Kit Document Scanner and flutter_doc_scanner classes intact
# under R8 full mode in release builds. play-services-mlkit-document-scanner
# ships without consumer ProGuard rules, which causes an uncaught
# RuntimeException in FlutterDocScannerPlugin.onMethodCall in release APKs.
-keep class com.google.mlkit.vision.documentscanner.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_document_scanner.** { *; }
-keep class com.google.mlkit.common.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.shirsh.flutter_doc_scanner.** { *; }
