# Release checklist

- [ ] The `tests` workflow is green on `main`
- [ ] The `live` workflow is green, or its failure is explained by the API it calls
- [ ] [Smoke checklist](../tests/smoke-checklist.md) done in Power BI Desktop with the file being released
- [ ] `[Version]` updated in `connectors/SwaggerBridgeGeneric/src/00-prelude.pq`
- [ ] `CHANGELOG.md` has a dated heading for the version
- [ ] Tag pushed: `git tag vX.Y.Z; git push origin vX.Y.Z`

Pushing the tag builds, tests and publishes `SwaggerBridgeGeneric.mez` with its SHA-256. OAuth connectors are never published, because they contain their client secret.
