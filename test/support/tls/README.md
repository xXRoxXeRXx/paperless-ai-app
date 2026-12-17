# Test-only TLS certificates

Used by `test/core/instance/device_trust_store_test.dart` to run a local
HTTPS server behind an internal CA, and by the Client Certificate tests
for a server that requires mutual TLS. Nothing here protects anything
real.

- `ca.pem` / `ca.der`: "Paperless-AI Test CA". Its private key was
  discarded after signing, so it cannot issue further certificates.
- `server.pem` / `server.key`: a `localhost` / `127.0.0.1` server
  certificate signed by that CA, valid for 100 years.
- `other-ca.der`: an unrelated CA (key discarded) that must not make the
  server trusted.
- `client-ca.pem`: "Paperless-AI Test Client CA", which the mutual TLS test
  server trusts for client certificates. Its key was discarded too.
- `client.p12`: "CN=Test Device, O=Paperless-AI Tests", a client
  certificate (EC P-256, valid for 100 years) signed by that CA, with its
  key and the CA certificate. Password `test`.
- `client-nokey.p12`: the same certificate without its key. Password
  `test`.
- `other-client.p12`: a self-signed "CN=Untrusted Device" with its key,
  which the test server must refuse. Password `test`.
