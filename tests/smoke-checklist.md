# Smoke checklist (tier 3 — manual)

Run before every release. ~10 minutes.

## Setup
- [ ] Copy `dist/SwaggerBridgeGeneric.mez` to `%USERPROFILE%\Documents\Power BI Desktop\Custom Connectors\`
- [ ] Restart Power BI Desktop

## Connector A — Petstore v3 (Anonymous)
- [ ] Connect to `https://petstore3.swagger.io/api/v3/openapi.json` with Anonymous auth
- [ ] Navigator shows 19+ endpoints
- [ ] `findPetsByStatus(status="available")` returns a table
- [ ] No diagnostics row appears

## Connector A — GitHub v3 (Bearer)
- [ ] Connect to `https://api.github.com/openapi.json` (or local fixture) with Key auth, key location = Bearer
- [ ] `listPublicRepositories()` returns a table

## Connector A — Stripe v3 (Bearer, partial)
- [ ] Connect to `https://raw.githubusercontent.com/stripe/openapi/master/openapi/spec3.json` with Bearer
- [ ] Diagnostics row appears (Stripe spec has medium-confidence pagination signals on some endpoints)
- [ ] `listCustomers` returns a table when MaxPages=1

## Refresh
- [ ] Save the `findPetsByStatus` query to a `.pbix`
- [ ] Refresh once — completes in < 10s

Sign-off: __________________  Date: __________
