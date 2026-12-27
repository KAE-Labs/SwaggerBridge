# Certification

v1 ships as a **manually installed `.mez`** rather than a Microsoft-certified connector. Certification is a long, gated process and is deferred to v2.

## Manual install (end-user instructions)

1. Download the signed `.mez` from the GitHub Releases page.
2. Copy it to `%USERPROFILE%\Documents\Power BI Desktop\Custom Connectors\` (create the folder if absent).
3. In Power BI Desktop, go to `File -> Options and settings -> Options -> Security -> Data Extensions`. Choose **"Allow any extension to load without validation or warning"** (or **"Validate and warn"** for signed connectors only -- preferred if your build is signed).
4. Restart Power BI Desktop.
5. Get Data -> Other -> SwaggerBridge by KAE Labs (or one of the per-API connectors) -> Connect.

## Gateway install (admin instructions)

1. RDP into the gateway machine.
2. Copy the signed `.mez` to `%ProgramFiles%\On-premises data gateway\CustomConnectors\` (create folder if absent).
3. Restart the **On-premises data gateway service**.
4. In the Power BI Service, edit the gateway -> Connectors tab -> confirm the new connector appears.

## Why we punt on certification for v1

- Certification requires Microsoft review (weeks/months).
- The generated-per-API connector pattern multiplies the certification surface -- each OAuth fork would need its own cert.
- The manually-installed `.mez` covers personal + small-team scenarios.

Re-evaluate for v2 when (a) usage demands it and (b) the API surface is stable.