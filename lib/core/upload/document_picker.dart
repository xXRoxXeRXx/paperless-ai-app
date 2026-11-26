import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'upload_file.dart';

/// Lets the user choose files to upload from the device (device seam).
abstract interface class DocumentPicker {
  /// Opens the system picker for PDFs and images, several at once. Empty
  /// when the user cancelled.
  Future<List<UploadFile>> pick();
}

/// [DocumentPicker] with the system file picker.
class DeviceDocumentPicker implements DocumentPicker {
  const DeviceDocumentPicker();

  @override
  Future<List<UploadFile>> pick() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: UploadFile.supportedExtensions,
    );
    return [
      for (final file in picked)
        UploadFile(
          name: file.name,
          mimeType:
              UploadFile.mimeTypeFor(file.name) ?? 'application/octet-stream',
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
