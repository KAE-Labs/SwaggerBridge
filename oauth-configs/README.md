# OAuth connector configs

One JSON per API. Each file produces a `.mez` named `SwaggerBridge.<Name>.mez` when you run:

```powershell
./tools/forge.ps1 build oauth --config oauth-configs/<name>.json
```

## Schema

| Field | Required | Notes |
|---|---|---|
| `name`            | yes | Display name. Becomes the connector's `kind` suffix. |
| `kind`            | yes | Must match `SwaggerBridge.<Name>`. Becomes the M `section` name. |
| `label`           | yes | Shown in Power BI's "Get Data" tile. |
| `buttonText`      | yes | "Connect" button text. |
| `buttonHelp`      | yes | Tooltip for the button. |
| `learnMoreUrl`    | no  | "Learn more" link in the publish record. |
| `specUrl`         | yes | URL of the OpenAPI / Swagger spec. |
| `baseUrlOverride` | no  | Force a base URL instead of using `servers[0].url` / `host+basePath`. |
| `oauth.clientIdFile`     | yes | Path to a file containing the OAuth client_id (gitignored). |
| `oauth.clientSecretFile` | yes | Path to a file containing the OAuth client_secret (gitignored). |
| `oauth.authorizeUrl`     | yes | OAuth authorize endpoint. |
| `oauth.tokenUrl`         | yes | OAuth token endpoint. |
| `oauth.scopes`           | yes | List of strings; joined with spaces in the authorize URL. |
| `oauth.redirectUri`      | no  | Defaults to `https://oauth.powerbi.com/views/oauthredirect.html`. |
| `oauth.usePKCE`          | no  | `true` to use PKCE (RFC 7636) instead of client_secret. Default `false`. |
| `oauth.tokenAuthMethod`  | no  | `"client_secret_basic"` (default) or `"client_secret_post"`. |
| `oauth.testEndpoint`     | no  | Relative path used by `TestConnection`. Defaults to `/`. |
| `pagination.defaultMode` | no  | One of `auto`, `page`, `offset`, `cursor`, `link`, `none`. |
| `pagination.overrides`   | no  | Map of `endpointName -> mode + mode-specific config`. See spec §6.3. |
| `version`                | yes | Connector version (semver). Used in the `.pq` banner and Publish record. |

## Secrets

`clientIdFile` / `clientSecretFile` paths are read at **build time** and packaged into the `.mez` as `Extension.Contents("client_id")` / `Extension.Contents("client_secret")`. The `secrets/` folder is gitignored.

Alternative: leave the file paths null and set `$env:<NAME>_CLIENT_ID` / `$env:<NAME>_CLIENT_SECRET`. The generator falls back to env vars when the files don't exist.
