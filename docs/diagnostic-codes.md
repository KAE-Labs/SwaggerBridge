# Diagnostic codes

Codes are part of SwaggerBridge's public contract. The wording of a message can change between releases, but the code string cannot.

The source of truth for the code list is `Diagnostics.KnownCodes` in [shared/parser/10-Diagnostics.pq](../shared/parser/10-Diagnostics.pq). Tests assert that every code emitted at runtime is registered there.

## Severity vocabularies

- **Diagnostic-entry severity** (`info` / `warning`) is the value of the `Severity` column inside the `!_Diagnostics` sentinel row. Only `info` and `warning` appear there — anything more serious causes `Parse` (or endpoint invocation) to throw.
- **Surfacing tier** (`info` / `warning` / `throws`) describes how each *code* reaches the user.

## Codes

| Code | Surfacing tier | Triggered by |
|---|---|---|
| `spec.version-unsupported` | throws | Spec declares a version SwaggerBridge doesn't handle (e.g., OpenAPI 4.0) |
| `endpoint.ref-broken` | warning | `$ref` in endpoint response/parameter schema didn't resolve |
| `endpoint.no-operation-id` | info | Path-derived name used instead of `operationId` |
| `endpoint.name-collision` | info | Two endpoints generated the same name; suffix added |
| `endpoint.unknown-method` | warning | Non-GET method ignored (v1 is GET-only) |
| `endpoint.skipped` | warning | Endpoint couldn't be built into a function |
| `type.fallback-any` | info | OpenAPI type mapped to `any` |
| `type.oneof-collapsed` | info | `oneOf` / `anyOf` collapsed to `record` |
| `pagination.medium-confidence` | warning | Medium-confidence detection applied (see spec §6.1) |
| `pagination.ambiguous` | warning | Endpoint will error on invocation due to unclear pagination |
| `pagination.invocation-failed` | throws | Endpoint with ambiguous pagination was invoked |
| `ref.external-fetch-failed` | warning | External `$ref` HTTP fetch failed |