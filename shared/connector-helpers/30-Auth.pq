// Auth — resolves auth style and builds request headers/query for Connector A.
// Spec §5.1 table is the source of truth.
//
// Surface API:
//   Auth.ResolveStyle(keyLocation, spec, credential) -> [Mode, HeaderName?, QueryName?]
//   Auth.BuildHeaders(credential, authStyle, spec)   -> record
//   Auth.BuildQuery(credential, authStyle, spec)     -> record

shared Auth.ResolveStyle = (keyLocation as nullable text, spec as record, credential as record) as record =>
    let
        kind = Record.FieldOrDefault(credential, "AuthenticationKind", "Anonymous"),
        // For non-Key credentials, keyLocation is a no-op.
        explicit = if keyLocation = null or keyLocation = "Auto" then null else keyLocation,

        // Auto / Auto-fallback: consult spec
        schemes = Auth._GetSecuritySchemes(spec),
        firstApiKey = Auth._FirstSchemeOfType(schemes, "apiKey"),
        firstHttpBearer = Auth._FirstHttpBearer(schemes),

        result =
            if kind <> "Key" then
                // Basic / Anonymous / OAuth — auth style is fixed by the credential type
                [ Mode = if kind = "UsernamePassword" then "Basic" else if kind = "OAuth" then "Bearer" else "Anonymous" ]

            else if explicit = "Bearer" then
                [ Mode = "Bearer" ]

            else if explicit = "Header" then
                if firstApiKey <> null and firstApiKey[in] = "header" then
                    [ Mode = "ApiKeyHeader", HeaderName = firstApiKey[name] ]
                else
                    [ Mode = "ApiKeyHeader", HeaderName = "Authorization" ]

            else if explicit = "Query" then
                if firstApiKey <> null and firstApiKey[in] = "query" then
                    [ Mode = "ApiKeyQuery", QueryName = firstApiKey[name] ]
                else
                    [ Mode = "ApiKeyQuery", QueryName = "api_key" ]

            else  // Auto
                if firstApiKey <> null and firstApiKey[in] = "header" then
                    [ Mode = "ApiKeyHeader", HeaderName = firstApiKey[name] ]
                else if firstApiKey <> null and firstApiKey[in] = "query" then
                    [ Mode = "ApiKeyQuery", QueryName = firstApiKey[name] ]
                else if firstHttpBearer <> null then
                    [ Mode = "Bearer" ]
                else
                    [ Mode = "ApiKeyHeader", HeaderName = "Authorization" ]
    in
        result;

shared Auth._GetSecuritySchemes = (spec as record) as record =>
    if Record.HasFields(spec, {"securityDefinitions"}) then spec[securityDefinitions]
    else if Record.HasFields(spec, {"components"}) and Record.HasFields(spec[components], {"securitySchemes"}) then spec[components][securitySchemes]
    else [];

shared Auth._FirstSchemeOfType = (schemes as record, t as text) as nullable record =>
    let
        names = Record.FieldNames(schemes),
        matching = List.Select(names, each Record.FieldOrDefault(Record.Field(schemes, _), "type", null) = t),
        first = if List.IsEmpty(matching) then null else Record.Field(schemes, matching{0})
    in
        first;

shared Auth._FirstHttpBearer = (schemes as record) as nullable record =>
    let
        names = Record.FieldNames(schemes),
        matching = List.Select(names, each
            Record.FieldOrDefault(Record.Field(schemes, _), "type", null) = "http"
            and Record.FieldOrDefault(Record.Field(schemes, _), "scheme", null) = "bearer"),
        first = if List.IsEmpty(matching) then null else Record.Field(schemes, matching{0})
    in
        first;

shared Auth.BuildHeaders = (credential as record, authStyle as record, spec as record) as record =>
    let
        kind = Record.FieldOrDefault(credential, "AuthenticationKind", "Anonymous")
    in
        if authStyle[Mode] = "Basic" then
            let
                u = Record.FieldOrDefault(credential, "Username", ""),
                p = Record.FieldOrDefault(credential, "Password", ""),
                token = Binary.ToText(Text.ToBinary(u & ":" & p), BinaryEncoding.Base64)
            in
                [ Authorization = "Basic " & token ]
        else if authStyle[Mode] = "Bearer" then
            let
                token = if kind = "Key" then credential[Key]
                        else if kind = "OAuth" then credential[access_token]
                        else ""
            in
                [ Authorization = "Bearer " & token ]
        else if authStyle[Mode] = "ApiKeyHeader" then
            Record.AddField([], authStyle[HeaderName], Record.FieldOrDefault(credential, "Key", ""))
        else
            [];

shared Auth.BuildQuery = (credential as record, authStyle as record, spec as record) as record =>
    if authStyle[Mode] = "ApiKeyQuery" then
        Record.AddField([], authStyle[QueryName], Record.FieldOrDefault(credential, "Key", ""))
    else
        [];
