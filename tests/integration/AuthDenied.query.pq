// credential: Anonymous http://localhost:8099/specs/
// expect-error: rejected the credentials
// A credential error stops the whole query, so Power BI can ask for new credentials.
SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/header.json"){[Name = "whoami"]}[Data]()
