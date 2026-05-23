// SwaggerBridge — public entry points.
// All five `shared` identifiers below are surfaced from the assembled connector.
// Spec §4.1.

shared SwaggerBridge.Parse = (spec as binary, options as nullable record) as table =>
    let
        opts = SwaggerBridge._WithDefaults(options),
        version = SwaggerBridge.DetectVersion(spec)
    in
        if version = "2.0" then Parser.V2.Parse(spec, opts)
        else                    Parser.V3.Parse(spec, opts);

shared SwaggerBridge.DetectVersion = (spec as binary) as text =>
    let
        doc = Json.Document(spec),
        swaggerField = Record.FieldOrDefault(doc, "swagger", null),
        openapiField = Record.FieldOrDefault(doc, "openapi", null),
        version =
            if swaggerField = "2.0" then "2.0"
            else if openapiField <> null and Text.StartsWith(openapiField, "3.0") then "3.0"
            else if openapiField <> null and Text.StartsWith(openapiField, "3.1") then "3.1"
            else error [
                Reason = "SwaggerBridge.SpecInvalid",
                Message = "Unsupported spec version. SwaggerBridge supports Swagger 2.0 and OpenAPI 3.0 / 3.1.",
                Detail = [Swagger = swaggerField, OpenApi = openapiField]
            ]
    in
        version;

shared SwaggerBridge.GetServers = (spec as binary) as list =>
    let
        doc = Json.Document(spec),
        version = SwaggerBridge.DetectVersion(spec),
        urls =
            if version = "2.0" then
                let
                    host     = Record.FieldOrDefault(doc, "host", null),
                    basePath = Record.FieldOrDefault(doc, "basePath", ""),
                    schemes  = Record.FieldOrDefault(doc, "schemes", { "https" })
                in
                    if host = null then {}
                    else List.Transform(schemes, each _ & "://" & host & basePath)
            else
                List.Transform(Record.FieldOrDefault(doc, "servers", {}), each Record.FieldOrDefault(_, "url", ""))
    in
        urls;

shared SwaggerBridge.GetSecuritySchemes = (spec as binary) as record =>
    let
        doc = Json.Document(spec),
        version = SwaggerBridge.DetectVersion(spec)
    in
        if version = "2.0" then Record.FieldOrDefault(doc, "securityDefinitions", [])
        else Record.FieldOrDefault(Record.FieldOrDefault(doc, "components", []), "securitySchemes", []);

shared SwaggerBridge.MakePager = (style as text, config as record) as function =>
    // Escape hatch: callers provide their own fetch via closure.
    // The connector caller wraps this with a fetch fn matching their HTTP transport.
    (fetch as function) => Pagination.MakePager(style, config, fetch);

SwaggerBridge._WithDefaults = (options as nullable record) as record =>
    let
        o = if options = null then [] else options,
        withHeaders = if Record.HasFields(o, {"Headers"}) then o else Record.AddField(o, "Headers", []),
        withQuery   = if Record.HasFields(withHeaders, {"Query"})           then withHeaders else Record.AddField(withHeaders, "Query", []),
        withPag     = if Record.HasFields(withQuery, {"PaginationMode"})    then withQuery   else Record.AddField(withQuery, "PaginationMode", "auto"),
        withMax     = if Record.HasFields(withPag, {"MaxPages"})            then withPag     else Record.AddField(withPag, "MaxPages", null),
        withSupp    = if Record.HasFields(withMax, {"SuppressDiagnosticsRow"}) then withMax  else Record.AddField(withMax, "SuppressDiagnosticsRow", false),
        withDep     = if Record.HasFields(withSupp, {"IncludeDeprecated"})  then withSupp    else Record.AddField(withSupp, "IncludeDeprecated", false),
        withMore    = if Record.HasFields(withDep, {"IncludeMoreColumns"})  then withDep     else Record.AddField(withDep, "IncludeMoreColumns", false),
        withExt     = if Record.HasFields(withMore, {"IncludeExtensions"})  then withMore    else Record.AddField(withMore, "IncludeExtensions", false),
        withOver    = if Record.HasFields(withExt, {"PaginationOverrides"}) then withExt     else Record.AddField(withExt, "PaginationOverrides", []),
        withBase    = if Record.HasFields(withOver, {"BaseUrlOverride"})    then withOver    else Record.AddField(withOver, "BaseUrlOverride", null),
        withCustom  = if Record.HasFields(withBase, {"CustomPager"})        then withBase    else Record.AddField(withBase, "CustomPager", null)
    in
        withCustom;
