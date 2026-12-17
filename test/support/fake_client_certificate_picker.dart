import 'dart:typed_data';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:paperless_ai/core/instance/client_certificate.dart';
import 'package:paperless_ai/core/instance/instance_error.dart';
import 'package:paperless_ai/features/connect/data/client_certificate_picker.dart';
import 'package:paperless_ai/features/connect/presentation/connect_flow_controller.dart';

import 'client_certificates.dart';

/// Hands out a Client Certificate file as if the user chose it in the
/// system picker (device seam).
class FakeClientCertificatePicker implements ClientCertificatePicker {
  FakeClientCertificatePicker([this.file]);

  /// What the next [pick] returns; null simulates a cancelled picker.
  PickedCertificateFile? file;

  @override
  Future<PickedCertificateFile?> pick() async => file;
}

/// Overrides for a widget test of the Client Certificate: [picker] hands
/// out `device.p12`, and the reader opens it as [certificate] with
/// [testCertificatePassword] and refuses any other password. A widget
/// test cannot run the real reader, which opens a loopback TLS server.
List<Override> clientCertificateOverrides(
  ClientCertificate certificate, {
  FakeClientCertificatePicker? picker,
}) => [
  clientCertificatePickerProvider.overrideWithValue(
    picker ??
        FakeClientCertificatePicker(
          PickedCertificateFile(name: 'device.p12', bytes: pkcs12Fixture()),
        ),
  ),
  clientCertificateReaderProvider.overrideWithValue(
    (Uint8List bytes, String password) async =>
        password == testCertificatePassword
        ? certificate
        : throw const InvalidClientCertificateError(
            ClientCertificateProblem.wrongPassword,
          ),
  ),
];
