# Security Policy

## Supported Versions

During early beta (`0.x`), security fixes are applied to the latest release on `main`.

| Version | Supported |
| ------- | --------- |
| `0.1.x` | Yes       |

## Reporting a Vulnerability

Please **do not** open a public GitHub issue for security vulnerabilities.

Instead, report vulnerabilities privately via **GitHub Private Vulnerability Reporting** (Security Advisories):

1. Go to the **Security** tab of this repository.
2. Click **Report a vulnerability** to open a private advisory.
3. Include a clear description of the issue, steps to reproduce, and affected version/platform.

You can expect an acknowledgement within a few days. Once a fix is ready, we will coordinate disclosure and credit you if desired.

## Security Design Notes

- Connections to a Paperless-AI Instance require **HTTPS**.
- API Keys are stored in the OS **Keychain** (iOS) or **Keystore** (Android) via `flutter_secure_storage`.
- Archive Chat and Document Chat histories are stored on-device only and cleared when disconnecting from an Instance.
- Please make sure never to include real API Keys, private server URLs, or personal documents in bug reports or logs.
