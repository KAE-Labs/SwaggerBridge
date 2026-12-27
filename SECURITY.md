# Security Policy

## Supported versions

Only the [latest release](https://github.com/KAE-Labs/SwaggerBridge/releases/latest) gets security fixes. Please update before reporting.

## Reporting a vulnerability

Please report vulnerabilities privately. Don't open a public issue.

- Preferred: [report it on GitHub](https://github.com/KAE-Labs/SwaggerBridge/security/advisories/new) (**Security > Report a vulnerability**).
- Or email contact@kaelabs.dev.

Include the SwaggerBridge version, your Power BI Desktop version, and steps to reproduce the problem. Leave out real API keys, passwords and data.

You can expect an acknowledgement within 72 hours. Reporters are credited in the release notes unless they prefer otherwise.

## How SwaggerBridge handles credentials

- Power BI stores your API key or password. SwaggerBridge reads it from Power BI when it makes a request and doesn't save it.
- The OpenAPI document is requested without credentials first. They're sent to the document's host only if it answers 401 or 403.
- API requests, with your credentials, go to the server named in the document, or to the API base URL if you set one. Only connect to documents you trust.
- Next-page links are followed only on the same scheme, host and port as the API.
- With the **Query** key location, the key is part of the request URL, so servers and proxies may log it. Use a header when the API allows it.

## Scope

In scope, for example:

- Credentials sent somewhere other than described above, or shown in error messages.
- An OpenAPI document or API response that makes the connector do more than list and call that API's `GET` endpoints.
- Problems in the build or release process that could change the published `.mez`.

Out of scope:

- Vulnerabilities in Power BI, or in the APIs you connect to. Please report those to their owners.
- The connector being unsigned. The README explains the setting this requires.

## Checking a download

Each release includes `SHA256SUMS.txt`. Compare it with the output of:

```powershell
Get-FileHash SwaggerBridgeGeneric.mez -Algorithm SHA256
```
