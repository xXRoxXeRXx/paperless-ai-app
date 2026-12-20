# Plain HTTP to a local Instance, on request

Narrows the "HTTPS only" rule of [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md).

> The local host rule below, which judges the host name, is superseded by [ADR 0009](0009-plain-http-only-to-local-addresses.md): the address the app connects to is checked instead. The rest of this ADR stays.

Many people reach their Instance only inside their home network or through a VPN (WireGuard, Tailscale), often by an IP address, and see no reason to set up TLS there (#253). The app now accepts a plain `http://` URL, but only to a **local host** and only after the user turns on **Allow local HTTP** under **Advanced sign-in options** in the connect flow. The switch says what it costs: the password, the two-factor code and the API Key or API Token travel in plain text.

A local host is one whose address alone shows that it stays in a home network or VPN: a private IPv4 address (10/8, 172.16/12, 192.168/16), Tailscale's CGNAT range (100.64/10), loopback or link-local, an IPv6 unique local, link-local or loopback address, `localhost`, a name ending in `.local`, `.lan`, `.home.arpa` or `.internal`, or a name without a dot (a Docker service or a MagicDNS short name). Names are never resolved for the check, so a public-looking name that resolves to a private address stays HTTPS-only; [#254](https://github.com/xXRoxXeRXx/paperless-ai-app/issues/254) (trusting user-installed CAs) covers that setup.

We rejected allowing HTTP to any host behind a warning, which is what other Paperless clients do: it makes it possible to send credentials in plain text across the internet. We rejected closing #253 as won't fix, because setting up an internal CA or a public certificate for a host that only ever lives in a home network is a real hurdle.

## Consequences

- `InstanceUrl.parse(input, allowLocalHttp:)` is the only gate. HTTP to a host that is not local is `InsecureUrlError`; HTTP to a local host without the switch is `LocalHttpNotAllowedError`, whose message names the switch. Without a typed scheme the URL still becomes `https://`.
- The switch is not stored. A stored Account with an `http://` URL counts as allowed (`InstanceUrl.stored`), so nothing needs migrating, and its local-host check still applies.
- Redirects are still never followed, so an Instance cannot downgrade the app from HTTPS to HTTP.
- The Instance page marks such an Account as **Unencrypted (HTTP)**.
- dart:io applies no cleartext policy of its own, so `android:usesCleartextTraffic="false"` and App Transport Security stay as they are: they keep any native traffic HTTPS-only, while the app's own Instance traffic follows the rules above.
