# Changelog

All notable changes to SwaggerBridge are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project adheres to [SemVer](https://semver.org/).

## [0.1.2] - 2026-12-27

- New icon.
- Power BI now lists the connector as "SwaggerBridge by KAE Labs". Existing reports are unaffected.

## [0.1.1] - 2026-12-26

- Rows that sit one level further down load as rows, with paging, instead of as a single row. Crossref does this: `{ "message": { "items": [...] } }`.
- Recognizes `offset` with `rows` as paging parameters.
- Optional text parameters left blank in Power BI Desktop are left out of the request. They were sent as empty values, which some APIs reject.

## [0.1.0] - 2026-12-26

First public version.

- Lists every `GET` endpoint in a Swagger 2.0, OpenAPI 3.0 or OpenAPI 3.1 JSON document.
- Endpoints are functions with named, typed parameters. Fixed choices show as dropdowns.
- Follows page, offset and cursor paging, `Link` headers, and next-page URLs in the response.
- API key (header, query or bearer), username and password, or anonymous sign-in.
- Relative server URLs are resolved, and the base URL can be overridden.
