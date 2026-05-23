# Release checklist

Run through this list before tagging a release.

- [ ] Tier 1 green on `main`
- [ ] Tier 2 green from last nightly (check the `tier2-integration` workflow)
- [ ] Tier 3 (manual smoke from `tests/smoke-checklist.md`) -- sign initials + date
- [ ] Version bumped in `connectors/SwaggerBridgeGeneric/src/10-config.pq` (`SwaggerBridgeGeneric.Version`)
- [ ] Version bumped in each `oauth-configs/<api>.json` that will ship in this release
- [ ] Signing certificate available (see `docs/certification.md` for setup)
- [ ] All `.mez` files signed via `MakePQX.exe sign` (see Task 15.2 / `docs/release-checklist.md` section Signing)
- [ ] `CHANGELOG.md` updated under a new dated header (`## [vX.Y.Z] -- YYYY-MM-DD`)
- [ ] Tag pushed: `git tag vX.Y.Z; git push --tags`
- [ ] GitHub Release created with the signed `.mez` files attached

## Signing

```powershell
$makePqx = (Get-ChildItem -Path "$env:USERPROFILE\.vscode\extensions" -Filter "MakePQX.exe" -Recurse | Select-Object -First 1 -ExpandProperty FullName)
& $makePqx sign dist/SwaggerBridgeGeneric.mez --certificate-thumbprint <thumbprint>
foreach ($f in Get-ChildItem dist/oauth/*.mez) {
    & $makePqx sign $f.FullName --certificate-thumbprint <thumbprint>
}
```

Verify:
```powershell
& $makePqx verify dist/SwaggerBridgeGeneric.mez
```