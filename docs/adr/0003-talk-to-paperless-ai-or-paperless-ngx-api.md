# The app talks to the Paperless-AI API or the Paperless-ngx API of the active Account

Supersedes [ADR 0001](0001-talk-only-to-paperless-ai-api.md).

The app connects to one Instance at a time, that of the active Account, and talks only to that Instance's own API: the Paperless-AI API when the Instance is a Paperless-AI server, the Paperless-ngx API when it is a Paperless-ngx server. It talks to nothing else. Which of the two applies is the Account's **Instance Type**, detected when the user enters the URL and stored on the Account.

ADR 0001 rejected a direct Paperless-ngx connection because it would need a second set of credentials, a second API client and a second configuration step. Two things changed. Multi-account support now exists, so a Paperless-ngx server is simply one more Account with its own credentials, set up through the same connect flow. And far more people run Paperless-ngx without Paperless-AI than with it; leaving them out is no longer worth the saved client code. Companion Mode stays as it is: it is a Paperless-AI Instance, and the app keeps talking to it through the Paperless-AI API.

## Consequences

- **One seam, at the repositories.** Documents, Metadata, Upload and Trash are interfaces with one implementation per Instance Type. Domain models, controllers and UI are shared and never see wire JSON. Features without a Paperless-ngx counterpart (Archive Chat, Document Chat, semantic search, Calendar, Libraries) have a Paperless-AI implementation only.
- **A separate Paperless-ngx client** sits next to `InstanceClient` in `lib/core/instance/`. It keeps the same rules: HTTPS only, no redirects followed, the secret only in a header (`Authorization: Token …`), every failure an `InstanceError`. All Paperless-ngx paths end with a trailing slash, because Django redirects otherwise and a redirect counts as "not a supported server".
- **Capabilities hide what an Instance Type cannot do.** A function the Paperless-ngx API does not offer is `unsupportedByInstanceType` and disappears from the UI, rather than showing as switched off by an administrator.
- **Version policy.** Paperless-ngx 2.16.0 or newer. Every request pins `Accept: application/json; version=9`, the one API version that 2.16–2.20 and every 3.x release accept. A server that answers 406 is rejected as unsupported. Moving to API v10 is a tracked follow-up (#153), due before Paperless-ngx may drop v9 in late July 2027.
- **Sign-out of a Paperless-ngx Account is local only.** Paperless-ngx has no endpoint to revoke a token, and rotating it would sign the user out of every other client.
- **The app keeps its name.** App name, package IDs and store listing stay "Paperless-AI"; only the descriptions mention Paperless-ngx.
