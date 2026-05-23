# Tier 2 integration tests

Live-network tests against real APIs. Run manually with `./tools/forge.ps1 test integration` or via the nightly GitHub Action.

## Pre-requisites

1. Build the generic connector: `./tools/forge.ps1 build generic`
2. Set Anonymous credentials for the Swagger URLs being tested. Example:

   ```powershell
   $cred = & $env:PQTEST_EXE credential-template -e dist/SwaggerBridgeGeneric.mez `
     -q tests/integration/Petstore.Live.query.pq --prettyPrint --authenticationKind Anonymous
   $cred | Out-File -FilePath petstore_cred.json -Encoding utf8
   Get-Content petstore_cred.json | & $env:PQTEST_EXE set-credential `
     -e dist/SwaggerBridgeGeneric.mez -q tests/integration/Petstore.Live.query.pq
   ```

3. For OAuth connectors, complete the OAuth flow once via PQ SDK VS Code extension; pqtest will reuse the stored token until expiry.

## Files

| File | API | Auth | Notes |
|---|---|---|---|
| `Petstore.Live.query.pq` | petstore3.swagger.io | Anonymous | Smoke for v3 + auto-pagination |

Add new tests as needed when integrating a new OAuth API.

## Fixture policy

Tier 1 tests use **inline M-record fixtures** for most cases (small, focused, no JSON-vs-test drift). Fixtures-as-files are reserved for specs that test the JSON-parsing path itself (`v2/petstore-minimal.json`, `v3/petstore-minimal.json`, `v3.1/sample.yaml.json`). The full file-fixture set named in spec §9.2 will be backfilled lazily as real-world failures demand them.
