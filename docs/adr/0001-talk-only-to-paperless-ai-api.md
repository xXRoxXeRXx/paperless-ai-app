# The app talks only to the Paperless-AI API, never directly to Paperless-ngx

Status: Superseded by [ADR 0003](0003-talk-to-paperless-ai-or-paperless-ngx-api.md).

The app connects to one Instance at a time (that of the active Account) and uses only its own `/api/*` surface. In Companion Mode the Instance forwards documents, metadata and upload to Paperless-ngx behind the same endpoints, so one client covers both archive modes. We rejected a direct Paperless-ngx backend (and the `/ngx` compatibility API) because it would need a second set of credentials, a second API client and a second configuration step, and the existing ngx apps already serve that need. Capabilities that differ by mode (Libraries, upload status tracking) are detected at connect time and hidden where unavailable.
