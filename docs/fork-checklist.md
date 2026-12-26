# Adding a new OAuth-backed connector

> **Personal use only.** The client secret is packed inside the built `.mez`, where anyone who has the file can read it. Don't share or publish these builds. They aren't part of SwaggerBridge releases.

The generator pattern means there's no fork to maintain -- you author one JSON file. Steps:

1. **Scaffold the config:**
   ```powershell
   ./tools/forge.ps1 new oauth --name <ApiName>
   ```

2. **Edit `oauth-configs/<apiname>.json`** -- fill in `specUrl`, the OAuth endpoints, scopes, and `tokenAuthMethod`. Use `oauth-configs/_example.json` for the field reference.

3. **Register an OAuth app** at the API vendor's developer console. The redirect URI **must** be `https://oauth.powerbi.com/views/oauthredirect.html` (Power BI hardcodes it).

4. **Drop secrets into `secrets/`:**
   ```powershell
   "actual-client-id"     | Out-File -Encoding utf8 -NoNewline secrets/<api>_client_id
   "actual-client-secret" | Out-File -Encoding utf8 -NoNewline secrets/<api>_client_secret
   ```
   Alternative: set `$env:<API>_CLIENT_ID` / `$env:<API>_CLIENT_SECRET`.

5. **Build:**
   ```powershell
   ./tools/forge.ps1 build oauth --config oauth-configs/<apiname>.json
   ```

6. **Smoke-test in Power BI Desktop** (see `tests/smoke-checklist.md`). Connect, run a query, refresh.

7. **Commit:** the config goes into git; the secrets stay local (gitignored).

## Why there's no fork

A single shared parser is inlined into every connector at build time. When the parser changes, every connector picks up the change on the next `forge build all` -- no per-fork merge.

## Spec quirks worth knowing

- Some vendors require `tokenAuthMethod = "client_secret_post"` (e.g., Twitch); others `"client_secret_basic"` (e.g., Stripe). When in doubt, try basic first -- most vendors accept it.
- Some vendors use non-standard scope joiners (comma rather than space). Override via `pagination.overrides` for endpoint-level oddities; for auth-level oddities you'll need a custom token method -- that's currently a fork-not-config limitation (open issue).
- PKCE (`usePKCE: true`) eliminates the need for `client_secret`. The generator still requires the file to be present (it's not used at runtime), so put any value in `secrets/<api>_client_secret`.