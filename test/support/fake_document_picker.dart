import 'dart:convert';
import 'dart:typed_data';

import 'package:paperless_ai/core/upload/document_picker.dart';
import 'package:paperless_ai/core/upload/upload_file.dart';

/// Hands out files as if the user chose them in the system picker
/// (device seam).
class FakeDocumentPicker implements DocumentPicker {
  FakeDocumentPicker([List<UploadFile>? files])
    : files = files ?? [fakeUploadFile('Letter.pdf')];

  /// What the next [pick] returns; empty simulates a cancelled picker.
  List<UploadFile> files;

  /// How often the picker was opened.
  int opened = 0;

  /// What the next [pickPhotos] returns; empty simulates a cancelled
  /// picker.
  List<UploadFile> photos = [fakeUploadFile('IMG_0001.jpg')];

  /// How often the photos were opened.
  int photosOpened = 0;

  @override
  Future<List<UploadFile>> pick() async {
    opened++;
    return files;
  }

  @override
  Future<List<UploadFile>> pickPhotos() async {
    photosOpened++;
    return photos;
  }
}

/// A small file named [name], typed by its extension.
UploadFile fakeUploadFile(String name) => UploadFile.fromBytes(
  Uint8List.fromList(utf8.encode('%PDF-1.4 $name ${'x' * 4000}')),
  name: name,
);
