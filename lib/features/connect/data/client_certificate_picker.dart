import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/instance/client_certificate.dart';

/// A file the user picked as their Client Certificate, not yet checked.
class PickedCertificateFile {
  const PickedCertificateFile({required this.name, required this.bytes});

  /// The file's name, to show which one was picked.
  final String name;

  /// Secret: the PKCS#12 file with the private key.
  final Uint8List bytes;

  @override
  String toString() => 'PickedCertificateFile($name)';
}

/// Lets the user choose a Client Certificate file (device seam).
abstract interface class ClientCertificatePicker {
  /// Opens the system file picker for one file. Null when the user
  /// cancelled.
  Future<PickedCertificateFile?> pick();
}

/// [ClientCertificatePicker] with the system file picker.
class DeviceClientCertificatePicker implements ClientCertificatePicker {
  const DeviceClientCertificatePicker();

  /// Offers every file: not every system knows `.p12` and `.pfx` by a
  /// type to filter on, and the check that follows refuses anything that
  /// is no PKCS#12 file. Reads at most one byte more than
  /// [maxClientCertificateBytes], so a large file is refused without being
  /// read whole.
  @override
  Future<PickedCertificateFile?> pick() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      bytes.add(chunk);
      if (bytes.length > maxClientCertificateBytes) break;
    }
    return PickedCertificateFile(name: file.name, bytes: bytes.takeBytes());
  }
}

/// The app's [ClientCertificatePicker]. Override in tests with a fake.
final clientCertificatePickerProvider = Provider<ClientCertificatePicker>(
  (ref) => const DeviceClientCertificatePicker(),
);
