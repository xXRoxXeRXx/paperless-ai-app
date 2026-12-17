# Client Certificate for a server that requires mutual TLS

Extends [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md) and [ADR 0005](0005-proxy-headers.md): the app still talks only to the active Account's Instance, but may now present a certificate of the user's choosing in every TLS handshake with it.

Many people protect their Instance with mutual TLS: the reverse proxy in front of it (nginx, Caddy, Traefik, HAProxy) only lets a client through that presents a certificate the proxy trusts (#265). The app presented none, so the handshake failed before the URL check reached the Instance. Proxy Headers do not help: the proxy checks the certificate during the handshake, before it sees any header.

The app now offers a **Client Certificate** under **Advanced sign-in options** in the connect flow: the user picks a PKCS#12 file (`.p12` / `.pfx`) and enters its password. The app checks it on the device before anything is sent, shows its subject and expiry, and from the URL check on presents it in every handshake with the Instance: API calls, the PDF viewer, thumbnails, downloads and background uploads all go through the same transport.

We rejected certificates from the system store (Android KeyChain, iOS configuration profiles) for now: Dart's TLS needs the private key itself, and the system store usually does not hand it out. A platform channel that does the handshake natively could follow later. Reading the certificate's subject and expiry with a PKCS#12 and ASN.1 parser of our own was rejected too: Dart's TLS reads the file already, so the app reads the certificate it would present by serving one TLS handshake to itself on the loopback address, without a new dependency.

## Consequences

- `ClientCertificate.read` is the only gate. A file that is not DER-encoded PKCS#12, a wrong password and a file without a private key are each an `InvalidClientCertificateError` with its own problem, before a request is sent. A file larger than 256 KiB is refused unread.
- The Client Certificate belongs to the Account, like Proxy Headers: the PKCS#12 bytes and the password are stored with its API Key or API Token in the Keychain or Keystore. They are secrets: nothing prints or logs them, and the Instance page shows only subject and expiry.
- The HTTP adapter is made per Account now: `instanceHttpAdapters` builds a `SecurityContext` that trusts the user-installed CAs and presents the Account's certificate. Every client still owns its adapter (#254). The identity provider of a Paperless-ngx single sign-on (ADR 0006) never gets the certificate: it is no part of the Instance.
- A handshake that fails because the server asked for a certificate the app did not send, or refused the one it sent, is a `ClientCertificateRequiredError`: BoringSSL reports the server's TLS alert (`certificate_required`, `handshake_failure`, `bad_certificate`, `unknown_ca` and the like), and nginx answers HTTP 400 "No required SSL certificate was sent". The error says so, and the Advanced sign-in options open by themselves. A TLS 1.2 `handshake_failure` can also mean the two sides share no cipher; with Dart's TLS and a current server that is rare enough to point to the certificate.
- It cannot be changed on an existing Account. Signing in again as the same user at the same Instance replaces the Account, its Client Certificate included.
- Single sign-on in the system browser (ADR 0006, #261) does not use it: the browser presents a certificate from the system store, not the app's.
