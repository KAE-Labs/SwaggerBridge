# Smoke checklist

The automated tests cover the connector's logic. This covers what only Power BI Desktop shows. About 10 minutes.

- [ ] Copy `dist/SwaggerBridgeGeneric.mez` to `Documents\Power BI Desktop\Custom Connectors\` and restart Power BI Desktop
- [ ] **Get Data > Other** lists SwaggerBridge by KAE Labs with its icon

## Petstore, anonymous: `https://petstore3.swagger.io/api/v3/openapi.json`
- [ ] The connect dialog shows five fields with readable labels
- [ ] The Navigator lists the **Ready-to-load tables** folder and 8 endpoints
- [ ] `findPetsByStatus` shows a form with a **status** dropdown
- [ ] **Transform data**, then **Invoke** with `available`, returns rows with typed columns. **Close & Apply** loads them

## Transport for London, anonymous: `https://api.tfl.gov.uk/swagger/docs/v1`
Petstore's own inventory endpoint often returns a server error, so use this one to test plain Load.
- [ ] Ticking `Line_MetaModes` in **Ready-to-load tables** and choosing **Load** brings in rows, with True/false columns

## An API with a key or token
- [ ] The sign-in dialog offers Anonymous, Basic and Account key
- [ ] A wrong key asks for credentials again
- [ ] The right key returns rows

## Refresh
- [ ] Save the Petstore query to a `.pbix`, reopen it, and refresh

Signed off by: ______________  Date: __________
