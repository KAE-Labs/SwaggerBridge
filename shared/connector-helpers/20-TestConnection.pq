// TestConnection — minimum-cost probe for credential validity.
// Spec §10.1.1: Connector A's probe is a lightweight GET against the Swagger URL.

shared SwaggerBridge.TestConnection = (dataSourcePath as text) as list =>
    { "SwaggerBridgeGeneric.Contents", dataSourcePath };
