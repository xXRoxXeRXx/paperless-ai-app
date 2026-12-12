# Test-only TLS certificates

Used by `test/core/instance/device_trust_store_test.dart` to run a local
HTTPS server behind an internal CA. Nothing here protects anything real.

- `ca.pem` / `ca.der`: "Paperless-AI Test CA". Its private key was
  discarded after signing, so it cannot issue further certificates.
- `server.pem` / `server.key`: a `localhost` / `127.0.0.1` server
  certificate signed by that CA, valid for 100 years.
- `other-ca.der`: an unrelated CA (key discarded) that must not make the
  server trusted.
