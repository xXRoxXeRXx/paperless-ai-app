# Plain HTTP goes only to local addresses, checked when connecting

Supersedes the local host rule of [ADR 0004](0004-local-http-on-request.md). The rest of ADR 0004 stays: plain HTTP only with **Allow local HTTP** turned on, `http://` typed out, no redirects, and **Unencrypted (HTTP)** on the Instance page.

ADR 0004 judged the host name: an IP address, or a name ending in `.local`, `.lan`, `.home.arpa` or `.internal`, or one without a dot. Every VPN or home network with names of its own needed another exception: a Tailscale MagicDNS name such as `nas.tail1234.ts.net` was refused (#288), and so were NetBird, ZeroTier, Headscale with a domain of its own, split DNS and a public-looking name that points into the home network. A name check also proves nothing: a `.local` name that resolves to a public address passed it.

Now the address is checked, not the name. For a plain HTTP Instance the app resolves the host itself and connects only to an address in the home network or a VPN: a private IPv4 address (10/8, 172.16/12, 192.168/16), the CGNAT range Tailscale and other VPNs use (100.64/10), loopback, link-local, or an IPv6 unique local (which holds Tailscale's `fd7a:115c:a1e0::/48`), link-local or loopback address. A host that resolves to none of them fails before anything is sent, with the message that plain HTTP only works in the home network or a VPN. When a name resolves to local and public addresses, only the local ones are tried. Like Dart's own `Socket.startConnect`, the attempts are staggered (250 ms, or sooner when one fails) and the first socket wins, so a home LAN address that cannot be reached while away does not use up the timeout before the VPN address is tried.

The check sits in the `connectionFactory` of the `HttpClient` under a plain HTTP Instance (`localNetworkHttpAdapter`): the address that was checked is the one connected to, so a DNS answer that changes between check and request (DNS rebinding) cannot move the connection to the internet. HTTPS connections do not go through it and are unchanged, Client Certificates (ADR 0007) and user-installed CAs included.

The check covers only the app's own sockets. The system browser resolves names on its own, perhaps through public DNS over HTTPS past the VPN's split DNS, so single sign-on to Paperless-AI in the browser is refused for a plain HTTP Instance reached by a name (`SsoNeedsHttpsError`); with an IP address the browser connects to exactly that address, so it is allowed. Single sign-on to Paperless-ngx (ADR 0006) opens only the identity provider in the browser, which must be HTTPS anyway.

We rejected allowing HTTP to any host behind a warning again, for the reason in ADR 0004. We rejected adding name suffixes one by one: the list never ends and does not make the rule safer.

## Consequences

- `InstanceUrl.parse` no longer judges the host: `http://` is `LocalHttpNotAllowedError` without the switch and accepted with it. `isLocalHost` is gone; `isLocalAddress` in `lib/core/instance/local_network.dart` holds the address rule.
- `InstanceTransport` uses `localNetworkHttpAdapter` for a plain HTTP Instance when it is given no adapter, and `instanceHttpAdapters` gives one when asked with `plainHttp: true`. Every caller of the adapter factory must say whether the Instance is reached over plain HTTP.
- A plain HTTP host that resolves to no local address fails with `InsecureUrlError` when connecting, not while the address is typed.
- An Instance behind a VPN that hands out public addresses still needs HTTPS.
- A stored Account with an `http://` URL whose host now resolves to a public address stops connecting instead of sending its credentials in plain text.
