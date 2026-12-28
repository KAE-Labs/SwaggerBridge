# Changelog

All notable changes to SwaggerBridge are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project adheres to [SemVer](https://semver.org/).

## [0.2.0] - Unreleased

- Endpoints that need no input are also listed as tables, in a **Ready-to-load tables** folder. Tick one and choose Load. The functions are unchanged, so existing reports keep working.
- Columns get their data types from the document. A column whose values don't match the document is left as it was.
- YAML documents work, including references to other YAML files.
- Optional parameters in OpenAPI 3.1 documents, such as those FastAPI generates, can be filled in on the form, with a dropdown where there's a list of choices. Paging also keeps to the maximum page size these documents give; a larger one was rejected by the API.
- An endpoint that returns no rows still has its documented columns, so a refresh on a day without data doesn't break later steps.
- A clearer message when the URL is a documentation page instead of the document.

**In existing reports:** columns that had no type now have one. If a step relied on numbers or dates being text, it may need a change.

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
