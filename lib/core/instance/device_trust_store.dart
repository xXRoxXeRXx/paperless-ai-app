import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'client_certificate.dart';
import 'instance_error.dart';
import 'local_network.dart';

/// The CA certificates the user installed on the device (device seam).
///
/// Dart's TLS trusts the system CAs on its own, but on Android not the CAs
/// a user installed, such as the root of an internal CA. Those come from
/// here and are trusted in addition; the certificate check itself stays.
abstract interface class DeviceTrustStore {
  /// The user-installed CA certificates, DER-encoded. Empty when there are
  /// none or the platform needs none.
  Future<List<Uint8List>> userCertificates();
}

/// [DeviceTrustStore] of the device.
///
/// On Android it reads the `user:` entries of `AndroidCAStore` through the
/// `paperless_ai/trust_store` channel of the `paperless_device` plugin
/// (packages/paperless_device), registered in every engine. iOS needs
/// nothing: Dart's TLS asks the system trust, which includes a profile the
/// user fully trusted.
class DeviceTrustStoreChannel implements DeviceTrustStore {
  const DeviceTrustStoreChannel({@visibleForTesting this._platform});

  static const _channel = MethodChannel('paperless_ai/trust_store');

  final TargetPlatform? _platform;

  @override
  Future<List<Uint8List>> userCertificates() async {
    if ((_platform ?? defaultTargetPlatform) != TargetPlatform.android) {
      return const [];
    }
    try {
      final certificates = await _channel.invokeListMethod<Uint8List>(
        'userCertificates',
      );
      return certificates ?? const [];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }
}

/// [der] as a PEM `CERTIFICATE` block, the form [SecurityContext] reads.
String derToPem(Uint8List der) {
  final base64 = base64Encode(der);
  final lines = [
    for (var i = 0; i < base64.length; i += 64)
      base64.substring(i, i + 64 > base64.length ? base64.length : i + 64),
  ];
  return '-----BEGIN CERTIFICATE-----\n'
      '${lines.join('\n')}\n'
      '-----END CERTIFICATE-----\n';
}

/// Makes the HTTP adapter of a new Instance client, presenting the
/// Account's Client Certificate when it has one. [plainHttp] says the
/// client reaches its Instance over plain HTTP: its adapter must then
/// connect only into the home network or a VPN (ADR 0009). Null means
/// dio's default adapter, which the transport replaces with
/// [localNetworkHttpAdapter] for plain HTTP.
typedef InstanceHttpAdapterFactory = HttpClientAdapter? Function(
  ClientCertificate? clientCertificate, {
  required bool plainHttp,
});

/// Makes the HTTP adapters for the Instance clients: dio's network
/// adapter, with [certificates] trusted besides the system CAs and, for an
/// Account with one, its Client Certificate presented in every handshake
/// (ADR 0007). Null for a client when there is neither, which means dio's
/// default adapter. A client of a plain HTTP Instance gets
/// [localNetworkHttpAdapter]: it needs no certificates, and it must
/// connect only into the home network or a VPN (ADR 0009).
///
/// Every call makes a new adapter, so each client owns one: closing a
/// client closes its adapter for good, and a shared one would leave every
/// later client unable to connect (#254). The certificates are read once
/// and shared. A certificate that cannot be read is skipped and reported
/// to [onSkipped]; so is a Client Certificate, and the client then
/// connects without it.
InstanceHttpAdapterFactory instanceHttpAdapters(
  List<Uint8List> certificates, {
  void Function(Object error)? onSkipped,
}) {
  final trusted = [
    for (final der in certificates)
      if (_readable(der, onSkipped)) utf8.encode(derToPem(der)),
  ];
  final shared = trusted.isEmpty ? null : _trusting(trusted);
  return (clientCertificate, {required plainHttp}) {
    if (plainHttp) return localNetworkHttpAdapter();
    if (clientCertificate == null) {
      if (shared == null) return null;
      return IOHttpClientAdapter(
        createHttpClient: () => HttpClient(context: shared),
      );
    }
    final context = _trusting(trusted);
    try {
      clientCertificate.presentIn(context);
    } on InvalidClientCertificateError catch (e) {
      onSkipped?.call(e);
    }
    return IOHttpClientAdapter(
      createHttpClient: () => HttpClient(context: context),
    );
  };
}

bool _readable(Uint8List der, void Function(Object error)? onSkipped) {
  try {
    SecurityContext(withTrustedRoots: false)
        .setTrustedCertificatesBytes(utf8.encode(derToPem(der)));
    return true;
  } on TlsException catch (e) {
    onSkipped?.call(e);
    return false;
  }
}

SecurityContext _trusting(List<List<int>> pems) {
  final context = SecurityContext(withTrustedRoots: true);
  for (final pem in pems) {
    context.setTrustedCertificatesBytes(pem);
  }
  return context;
}
