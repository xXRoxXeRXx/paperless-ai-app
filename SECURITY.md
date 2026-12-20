# Security Policy

## Supported Versions

During early beta (`0.x`), security fixes are applied to the latest release on `main`.

| Version                  | Supported |
| ------------------------ | --------- |
| Latest `0.x` release     | Yes       |
| Older `0.x` releases     | No        |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately via **GitHub Private Vulnerability Reporting** (Security Advisories):

1. Go to the **Security** tab of this repository.
2. Click **Report a vulnerability** to open a private advisory.
3. Include a clear description of the issue, steps to reproduce, and affected version/platform.

You can expect an acknowledgement within a few days. Once a fix is ready, we will coordinate disclosure and credit you if desired.

## Security Design Notes

- Connections to an Instance require **HTTPS**, and the Instance's certificate is always verified. Besides the system CAs, the app trusts CA certificates the user installed on the device (on Android the user CA store, on iOS a fully trusted profile), so an Instance behind an internal CA works. Self-signed certificates without such a CA are rejected.
- Plain **HTTP** is accepted only after the user turns on **Allow local HTTP** under Advanced sign-in options, and it only ever goes to an address in the home network or a VPN (private, CGNAT/Tailscale, loopback or link-local IP addresses, IPv6 unique local addresses). The app resolves the host itself and checks the address it connects to, so a name that resolves to a public address is refused before anything is sent. Such an Account is marked **Unencrypted (HTTP)** on its Instance page. Redirects are never followed, so an Instance cannot move the app from HTTPS to HTTP. See [ADR 0004](docs/adr/0004-local-http-on-request.md) and [ADR 0009](docs/adr/0009-plain-http-only-to-local-addresses.md).
- A **Client Certificate** the user picks (a PKCS#12 file and its password) is presented only in TLS handshakes with the active Account's Instance, never to an identity provider, and is kept and redacted like API Keys. See [ADR 0007](docs/adr/0007-client-certificate.md).
- **Proxy Headers** the user enters for a reverse proxy in front of the Instance are sent only to that Instance, never replace the app's own headers, and are kept and redacted like API Keys. See [ADR 0005](docs/adr/0005-proxy-headers.md).
- API Keys are stored in the OS **Keychain** (iOS) or **Keystore** (Android) via `flutter_secure_storage`.
- Archive Chat and Document Chat histories are stored on-device only and cleared when disconnecting from an Instance.
- Please make sure never to include real API Keys, private server URLs, or personal documents in bug reports or logs.
