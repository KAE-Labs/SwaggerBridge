<div align="center">
  <img src=".github/banner.png" alt="SwaggerBridge by KAE Labs: turn any Swagger or OpenAPI document into Power BI tables" width="100%" />
</div>

# SwaggerBridge

A free Power BI connector that turns any Swagger or OpenAPI document into tables.

Paste the document's URL and SwaggerBridge lists every `GET` endpoint in the Navigator. Tick one and load it, or fill in its parameters first. It follows the API's paging and sets the column types for you.

> **Status:** beta. It's tested against a mock API and six public ones: Petstore, GitHub, the US National Weather Service, Crossref, GBIF and Transport for London.

## Install

1. Download `SwaggerBridgeGeneric.mez` from [Releases](https://github.com/KAE-Labs/SwaggerBridge/releases).
2. Copy it to `Documents\Power BI Desktop\Custom Connectors\`. Create the folder if it isn't there.
3. In Power BI Desktop, open **File > Options and settings > Options > Security > Data Extensions** and choose **Allow any extension to load without validation or warning**. The connector isn't signed, and this setting applies to every custom connector, so only install ones you trust.
4. Restart Power BI Desktop, then choose **Get Data > Other > SwaggerBridge by KAE Labs**.

Scheduled refresh in the Power BI service needs an on-premises data gateway with the same file in its custom connectors folder.

## Connect

| Field | What it does |
|---|---|
| Swagger / OpenAPI URL | The document itself, in JSON or YAML. Swagger 2.0, OpenAPI 3.0 and 3.1 all work. |
| Pagination mode | Leave on Auto. Set it if an endpoint says its paging is ambiguous. |
| Max pages per endpoint | Stops early. Useful while you explore a large API. |
| API key location | Where the key goes: a header, the query string, or as a bearer token. Auto reads it from the document. |
| API base URL | Where the API lives, if the document's server address is missing or wrong. |

Sign in with an API key or token (**Account key** in Power BI Desktop), a username and password (**Basic**), or anonymously.

Your credentials are sent to the server named in the document, or to the API base URL if you set one, so only connect to documents you trust.

## Get rows

**Endpoints that need no input** are in the **Ready-to-load tables** folder. Tick the ones you want and choose **Load**.

**Endpoints that need a value**, such as an ID, are functions, and so is every other endpoint if you want to set its optional filters:

1. In the Navigator, select the endpoint. Open the arrow next to **Load** and choose **Transform data**.
2. In the Power Query Editor, fill in the parameters and choose **Invoke**. The rows appear as a new query.
3. Choose **Home > Close & Apply**.

A table loads every page the API has. For a large API, set **Max pages per endpoint** when you connect, or use the function with a filter.

## Data types

Columns get the type the document gives them: text, whole number, decimal number, true/false, date, or date and time. If the values don't match the document, the column keeps its original values and no type is set. Columns the document doesn't describe have no type either.

Ready-to-load tables work out their columns from the document and the first page, so that previews stay quick. That has two effects on later pages: a value of the wrong type shows as an error in its cell, and a column that isn't in the document or on the first page is left out. The function for the same endpoint checks every row instead.

## Limits

- `GET` endpoints that return JSON. It never writes to an API.
- No OAuth sign-in. If the API issues personal access tokens, use one as the key with **Bearer**.
- Nested values load as records and lists. Expand them in Power Query.
- YAML takes longer to open than JSON, which you'll only notice with very large documents. If an API publishes both, use the JSON.
- Scheduled refresh through a gateway hasn't been tested yet.

## Develop

Needs Windows, PowerShell, Node, and the Power Query SDK extension for VS Code (which provides `PQTest.exe`).

```powershell
./tools/forge.ps1 build generic      # writes dist/SwaggerBridgeGeneric.mez
./tools/forge.ps1 test parser        # unit tests
./tools/forge.ps1 test integration   # against a local mock API
./tools/forge.ps1 test live          # against public APIs
```

More in [docs](docs/README.md). Found a document that doesn't load? [Open an issue](https://github.com/KAE-Labs/SwaggerBridge/issues) with its URL.

## License

[MIT](LICENSE). Some code comes from Microsoft's connector samples; see [third-party notices](THIRD-PARTY-NOTICES.md).

Made by [KAE Labs](https://kaelabs.dev).
