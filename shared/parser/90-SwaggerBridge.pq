// SwaggerBridge — public entry points.
// The `shared` identifiers below are surfaced from the assembled connector.

shared SwaggerBridge.Parse = (spec as binary, options as nullable record) as table =>
    // DetectVersion throws for anything unsupported.
    if SwaggerBridge.DetectVersion(spec) <> null then Parser.Parse(spec, SwaggerBridge._WithDefaults(options)) else null;

// Parses the document, with a readable error when it isn't JSON.
shared SwaggerBridge.ReadSpec = (spec as binary) as record =>
    let
        attempt = try Json.Document(spec)
    in
        if not attempt[HasError] and attempt[Value] is record then attempt[Value]
        else error Error.Record("SwaggerBridge.SpecNotJson",
            "That URL didn't return a JSON OpenAPI document. YAML isn't supported; many APIs publish a .json version alongside the .yaml.");

shared SwaggerBridge.DetectVersion = (spec as binary) as text =>
    let
        doc = SwaggerBridge.ReadSpec(spec),
        swagger = Record.FieldOrDefault(doc, "swagger", null),
        openapi = Text.From(Record.FieldOrDefault(doc, "openapi", ""))
    in
        if swagger = "2.0" then "2.0"
        else if Text.StartsWith(openapi, "3.0") then "3.0"
        else if Text.StartsWith(openapi, "3.1") then "3.1"
        else error [
            Reason = "SwaggerBridge.SpecInvalid",
            Message = "Unsupported document. SwaggerBridge reads Swagger 2.0 and OpenAPI 3.0 / 3.1.",
            Detail = [ Swagger = swagger, OpenApi = openapi ]
        ];

shared SwaggerBridge.GetServers = (spec as binary, optional specUrl as nullable text) as list =>
    { Parser.BaseUrl(SwaggerBridge.ReadSpec(spec), specUrl) };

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
