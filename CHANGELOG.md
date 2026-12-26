# Changelog

All notable changes to SwaggerBridge are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project adheres to [SemVer](https://semver.org/).

## [Unreleased]

First public version: 0.1.0.

- Lists every `GET` endpoint in a Swagger 2.0, OpenAPI 3.0 or OpenAPI 3.1 JSON document.
- Endpoints are functions with named, typed parameters. Fixed choices show as dropdowns.
- Follows page, offset and cursor paging, `Link` headers, and next-page URLs in the response.
- API key (header, query or bearer), username and password, or anonymous sign-in.
- Relative server URLs are resolved, and the base URL can be overridden.
