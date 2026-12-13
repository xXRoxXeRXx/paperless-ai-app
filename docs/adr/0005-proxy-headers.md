# Proxy Headers for an auth proxy in front of the Instance

Extends [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md): the app still talks only to the active Account's Instance, but may now add headers of the user's choosing to every request.

Some people put their Instance behind a reverse proxy that checks its own credentials before any request gets through, for example Caddy or Traefik with Authelia forward-auth, or Cloudflare Access (#257). The proxy answers the app with a redirect to its sign-in page, so the URL check fails before the app ever reaches the Instance. The people who asked want `/api/*` to stay behind the proxy, and the app's background work (uploads) must keep running without anyone signing in again.

The app now offers **Proxy Headers** under **Advanced sign-in options** in the connect flow: name and value pairs it sends with every request to the Instance, from the URL check on. The proxy checks them; the Instance never needs to know. For Authelia the user sends, say, `X-Proxy-Auth: Basic …` and lets the proxy map it to `Authorization` for the forward-auth check only, so the Paperless-ngx API Token in `Authorization` reaches the Instance unchanged. Cloudflare Access service tokens work the same way (`CF-Access-Client-Id`, `CF-Access-Client-Secret`).

We rejected three alternatives. A bypass rule for `/api/*` in the proxy needs no app change, but takes away the protection the users want. Fixed proxy credentials in `Authorization` or `Proxy-Authorization` collide with the Paperless-ngx API Token, or are not passed on to forward-auth by every proxy (the reporter's Caddy 2.11 did not pass `Proxy-Authorization` on). Signing in to the proxy in a WebView and reusing its session cookie supports two-factor sign-in, but the session expires, and with it every background upload until the user signs in again; scraping cookies out of a WebView is also what we refused for OIDC sign-in.

## Consequences

- `ProxyHeaders.parse` is the only gate. A name must be a valid HTTP header name and not one the app sets itself (`Authorization`, `x-api-key`, `Accept`, `Content-Type`, `Host` and the like); a value must be one line of visible ASCII text. Anything else is an `InvalidProxyHeaderError` before a request is sent.
- The Proxy Headers belong to the Account: they are stored with its API Key or API Token in the Keychain or Keystore, and the transport adds them under the protocol's own headers, which always win. Their values are secrets: nothing prints or logs them, and the Instance page shows only their names.
- They cannot be changed on an existing Account. Signing in again as the same user at the same Instance replaces the Account, its Proxy Headers included.
- A redirect is still never followed. It is now a `NotPaperlessAiError` marked `redirected`, whose message points to the Proxy Headers, and the Advanced sign-in options open by themselves.
- Proxy Headers go wherever the Instance URL goes, over plain HTTP too when the user allowed local HTTP (ADR 0004), like the other credentials.
