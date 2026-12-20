import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'instance_error.dart';

/// Resolves a host name to its addresses (DNS seam). An IP address
/// resolves to itself.
typedef HostLookup = Future<List<InternetAddress>> Function(String host);

/// The HTTP adapter for an Instance reached over plain HTTP (ADR 0009).
///
/// It resolves the host itself and connects only to an address in the
/// home network or a VPN (see [isLocalAddress]), never to any other. A
/// host that resolves to none fails with [InsecureUrlError] before a
/// single byte is sent, so credentials never go to the internet in plain
/// text, whatever the name looks like and however its DNS changes later.
///
/// The check sits at the socket the request goes over: the address that
/// was checked is the one connected to. Only `http` URLs without a proxy
/// are accepted.
HttpClientAdapter localNetworkHttpAdapter({HostLookup? lookup}) {
  final resolve = lookup ?? _systemLookup;
  return IOHttpClientAdapter(
    createHttpClient: () => HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionFactory = (uri, proxyHost, proxyPort) async {
        if (uri.scheme != 'http' || proxyHost != null) {
          throw const InsecureUrlError();
        }
        return _connectLocal(uri.host, uri.port, resolve);
      },
  );
}

/// Whether [address] stays in the home network or a VPN: a private IPv4
/// address (10/8, 172.16/12, 192.168/16), the CGNAT range Tailscale and
/// other VPNs use (100.64/10), loopback, link-local, or an IPv6 unique
/// local (which holds Tailscale's `fd7a:115c:a1e0::/48`), link-local or
/// loopback address. An IPv4-mapped IPv6 address counts as its IPv4
/// address.
bool isLocalAddress(InternetAddress address) {
  final b = address.rawAddress;
  if (address.type == InternetAddressType.IPv4) return _isLocalIPv4(b);
  if (address.type != InternetAddressType.IPv6) return false;
  if (_isIPv4Mapped(b)) return _isLocalIPv4(b.sublist(12));
  if (address.isLoopback) return true; // ::1
  return (b[0] & 0xfe) == 0xfc || // fc00::/7 unique local
      (b[0] == 0xfe && (b[1] & 0xc0) == 0x80); // fe80::/10 link-local
}

bool _isLocalIPv4(List<int> b) =>
    b[0] == 10 || // 10.0.0.0/8
    b[0] == 127 || // loopback
    (b[0] == 172 && b[1] >= 16 && b[1] <= 31) || // 172.16.0.0/12
    (b[0] == 192 && b[1] == 168) || // 192.168.0.0/16
    (b[0] == 169 && b[1] == 254) || // link-local
    (b[0] == 100 && b[1] >= 64 && b[1] <= 127); // 100.64.0.0/10

bool _isIPv4Mapped(List<int> b) {
  for (var i = 0; i < 10; i++) {
    if (b[i] != 0) return false;
  }
  return b[10] == 0xff && b[11] == 0xff;
}

Future<List<InternetAddress>> _systemLookup(String host) async {
  final address = InternetAddress.tryParse(host);
  if (address != null) return [address];
  return InternetAddress.lookup(host);
}

/// How long an attempt runs alone before the next address is tried as
/// well, as Dart's own `Socket.startConnect` staggers them.
const _stagger = Duration(milliseconds: 250);

/// Connects to the first local address of [host] that answers, IPv4
/// first. A further address is tried once the one before failed or after
/// [_stagger], so an address that never answers (a home LAN address while
/// away, next to the VPN address) does not use up the whole connection
/// timeout. The first socket wins; the other attempts are cancelled. The
/// lookup runs inside the connection, so the client's connection timeout
/// covers it.
ConnectionTask<Socket> _connectLocal(String host, int port, HostLookup lookup) {
  final attempts = <ConnectionTask<Socket>>[];
  final winner = Completer<Socket>();
  var cancelled = false;

  void cancelAttempts() {
    for (final attempt in attempts) {
      attempt.cancel();
    }
  }

  Future<Socket> connect() async {
    final local = (await lookup(host)).where(isLocalAddress).toList()
      ..sort((a, b) => _family(a).compareTo(_family(b)));
    if (local.isEmpty) throw const InsecureUrlError();
    var pending = local.length;

    for (final address in local) {
      if (cancelled || winner.isCompleted) break;
      final failed = Completer<void>();
      unawaited(() async {
        try {
          final task = await Socket.startConnect(address, port);
          attempts.add(task);
          if (cancelled || winner.isCompleted) task.cancel();
          final socket = await task.socket;
          if (winner.isCompleted) {
            socket.destroy();
          } else {
            winner.complete(socket);
            cancelAttempts();
          }
        } catch (e) {
          if (--pending == 0 && !winner.isCompleted) winner.completeError(e);
          failed.complete();
        }
      }());
      await Future.any([
        Future<void>.delayed(_stagger),
        failed.future,
        winner.future.then<void>((_) {}, onError: (Object _) {}),
      ]);
    }
    if (cancelled && !winner.isCompleted) {
      winner.completeError(const SocketException('Connection cancelled'));
    }
    return winner.future;
  }

  // HttpClient listens a moment later: an early failure, such as a host
  // without a local address, must not count as unhandled meanwhile.
  final socket = connect()..then<void>((_) {}, onError: (Object _) {});
  return ConnectionTask.fromSocket(socket, () {
    cancelled = true;
    cancelAttempts();
  });
}

int _family(InternetAddress address) =>
    address.type == InternetAddressType.IPv4 ? 0 : 1;
