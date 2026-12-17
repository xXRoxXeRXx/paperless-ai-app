import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'upload_file.dart';

/// Lets the user choose files to upload from the device (device seam).
abstract interface class DocumentPicker {
  /// Opens the system picker for every file type the app uploads, several
  /// at once. Empty
  /// when the user cancelled.
  Future<List<UploadFile>> pick();

  /// Opens the device's photos, several at once: the photo library on iOS,
  /// the system's image chooser (Photos, Gallery, Files) on Android. Empty
  /// when the user cancelled.
  Future<List<UploadFile>> pickPhotos();
}

/// [DocumentPicker] with the system file picker.
class DeviceDocumentPicker implements DocumentPicker {
  const DeviceDocumentPicker();

  @override
  Future<List<UploadFile>> pick() async => _uploadFiles(
    await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: UploadFile.supportedExtensions,
    ),
  );

  /// On iOS the photo library needs no permission (the system picker runs
  /// outside the app), and a photo comes as JPEG rather than HEIC, which
  /// every Instance reads.
  @override
  Future<List<UploadFile>> pickPhotos() async => _uploadFiles(
    await FilePicker.pickFiles(
      type: FileType.image,
      darwinOptions: const DarwinOptions(
        assetRepresentationMode: DarwinAssetRepresentationMode.compatible,
      ),
    ),
  );

  static Future<List<UploadFile>> _uploadFiles(
    List<PlatformFile> picked,
  ) async {
    return [
      for (final file in picked)
        UploadFile(
          name: file.name,
          mimeType: UploadFile.typeOf(file.name),
          length: file.lengthSync() ?? await file.length() ?? 0,
          openRead: file.readAsByteStream,
        ),
    ];
  }
}

/// The app's [DocumentPicker]. Override in tests with a fake.
final documentPickerProvider = Provider<DocumentPicker>(
  (ref) => const DeviceDocumentPicker(),
);
