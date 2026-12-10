# The app talks to the Paperless-AI API or the Paperless-ngx API of the active Account

Supersedes [ADR 0001](0001-talk-only-to-paperless-ai-api.md).

The app connects to one Instance at a time, that of the active Account, and talks only to that Instance's own API: the Paperless-AI API when the Instance is a Paperless-AI server, the Paperless-ngx API when it is a Paperless-ngx server. It talks to nothing else. Which of the two applies is the Account's **Instance Type**, detected when the user enters the URL and stored on the Account.

ADR 0001 rejected a direct Paperless-ngx connection because it would need a second set of credentials, a second API client and a second configuration step. Two things changed. Multi-account support now exists, so a Paperless-ngx server is simply one more Account with its own credentials, set up through the same connect flow. And far more people run Paperless-ngx without Paperless-AI than with it; leaving them out is no longer worth the saved client code. Companion Mode stays as it is: it is a Paperless-AI Instance, and the app keeps talking to it through the Paperless-AI API.

## Consequences

- **One seam, at the repositories.** Documents, Metadata, Upload and Trash are interfaces with one implementation per Instance Type. Domain models, controllers and UI are shared and never see wire JSON. Features without a Paperless-ngx counterpart (Archive Chat, Document Chat, semantic search, Calendar, Libraries) have a Paperless-AI implementation only.
- **A separate Paperless-ngx client** sits next to `InstanceClient` in `lib/core/instance/`. It keeps the same rules: HTTPS only, no redirects followed, the secret only in a header (`Authorization: Token …`), every failure an `InstanceError`. All Paperless-ngx paths end with a trailing slash, because Django redirects otherwise and a redirect counts as "not a supported server".
- **Capabilities hide what an Instance Type cannot do.** A function the Paperless-ngx API does not offer is `unsupportedByInstanceType` and disappears from the UI, rather than showing as switched off by an administrator.
- **Version policy.** Paperless-ngx 2.16.0 or newer. The app speaks API version 9 (2.16 and newer) or 10 (3.x) and names it in every request's `Accept: application/json; version=N`. A client starts with 9 and switches to 10 once an answer's `X-Api-Version` offers it; a newer version on offer is still spoken as 10. A request answered with 406 is sent once more with the other version, which covers a 3.x release that has dropped v9 (allowed from late July 2027); a server that refuses both is rejected as unsupported. Code that reads an answer accepts both shapes where they differ (`/api/tasks/` paginated with lower-case status and `related_document_ids` in v10; the document list's `all` replaced by `include_selection_data` in v10).
- **Sign-out of a Paperless-ngx Account is local only.** Paperless-ngx has no endpoint to revoke a token, and rotating it would sign the user out of every other client.
- **The app keeps its name.** App name, package IDs and store listing stay "Paperless-AI"; only the descriptions mention Paperless-ngx.
