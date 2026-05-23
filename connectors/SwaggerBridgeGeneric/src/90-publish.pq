// Generic connector entry. Takes a Swagger URL + auth, returns the nav table.

SwaggerBridgeGeneric.ContentsType =
    type function (
        swaggerUrl as (Uri.Type meta [
            Documentation.FieldCaption = Extension.LoadString("SwaggerUrlCaption"),
            Documentation.FieldDescription = Extension.LoadString("SwaggerUrlDescription"),
            Documentation.SampleValues = { "https://petstore3.swagger.io/api/v3/openapi.json" }
        ]),
        optional paginationMode as (type text meta [
            Documentation.FieldCaption = Extension.LoadString("PaginationModeCaption"),
            Documentation.FieldDescription = Extension.LoadString("PaginationModeDescription"),
            Documentation.AllowedValues = { "Auto", "Page", "Offset", "Cursor", "Link", "None" }
        ]),
        optional maxPages as (type number meta [
            Documentation.FieldCaption = Extension.LoadString("MaxPagesCaption"),
            Documentation.FieldDescription = Extension.LoadString("MaxPagesDescription")
        ]),
        optional keyLocation as (type text meta [
            Documentation.FieldCaption = Extension.LoadString("KeyLocationCaption"),
            Documentation.FieldDescription = Extension.LoadString("KeyLocationDescription"),
            Documentation.AllowedValues = { "Auto", "Header", "Query", "Bearer" }
        ])
    ) as table meta [
        Documentation.Name = "SwaggerBridge"
    ];

[DataSource.Kind = "SwaggerBridgeGeneric", Publish = "SwaggerBridgeGeneric.Publish"]
shared SwaggerBridgeGeneric.Contents =
    Value.ReplaceType(SwaggerBridgeGeneric.ContentsImpl, SwaggerBridgeGeneric.ContentsType);

SwaggerBridgeGeneric.ContentsImpl = (
    swaggerUrl as text,
    optional paginationMode as nullable text,
    optional maxPages as nullable number,
    optional keyLocation as nullable text
) as table =>
    let
        credential = Extension.CurrentCredential(),
        specBinary = Web.Contents(swaggerUrl),
        specRecord = Json.Document(specBinary),
        authStyle  = Auth.ResolveStyle(keyLocation, specRecord, credential),
        headers    = Auth.BuildHeaders(credential, authStyle, specRecord),
        queryParams= Auth.BuildQuery(credential, authStyle, specRecord),

        // Transport: every endpoint goes through SwaggerBridge.WebContents
        baseUrl = SwaggerBridgeGeneric._BaseUrlFromSpec(specRecord, swaggerUrl),
        webFn = (url as text, overrides as record) =>
            let
                // Strip baseUrl prefix to get RelativePath
                relPath = if Text.StartsWith(url, baseUrl) then Text.RemoveRange(url, 0, Text.Length(baseUrl)) else url,
                mergedQuery = Record.Combine({ queryParams, overrides })
            in
                SwaggerBridge.WebContents(baseUrl, relPath, [ Headers = headers, Query = mergedQuery ]),

        options = [
            Headers        = headers,
            Query          = queryParams,
            PaginationMode = if paginationMode = null or paginationMode = "Auto" then "auto" else Text.Lower(paginationMode),
            MaxPages       = maxPages,
            SuppressDiagnosticsRow = false,
            BaseUrlOverride = baseUrl,
            Web = webFn
        ],

        nav = SwaggerBridge.Parse(specBinary, options)
    in
        nav;

SwaggerBridgeGeneric._BaseUrlFromSpec = (spec as record, fallbackUrl as text) as text =>
    let
        // For v2: schemes[0] + host + basePath
        // For v3: servers[0].url
        version =
            if Record.FieldOrDefault(spec, "swagger", null) = "2.0" then "2.0"
            else if Text.StartsWith(Record.FieldOrDefault(spec, "openapi", ""), "3.") then "3.x"
            else "unknown",
        url =
            if version = "2.0" then
                let
                    host     = Record.FieldOrDefault(spec, "host", null),
                    basePath = Record.FieldOrDefault(spec, "basePath", ""),
                    schemes  = Record.FieldOrDefault(spec, "schemes", { "https" })
                in
                    if host = null then fallbackUrl else schemes{0} & "://" & host & basePath
            else if version = "3.x" then
                let servers = Record.FieldOrDefault(spec, "servers", {}) in
                    if List.Count(servers) > 0 then servers{0}[url] else fallbackUrl
            else
                fallbackUrl
    in
        url;

SwaggerBridgeGeneric = [
    TestConnection = SwaggerBridge.TestConnection,
    Authentication = [
        Key = [ KeyLabel = Extension.LoadString("KeyLocationCaption") ],
        UsernamePassword = [],
        Anonymous = []
    ],
    Label = Extension.LoadString("DataSourceLabel")
];

SwaggerBridgeGeneric.Publish = [
    Beta = true,
    Category = "Other",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    LearnMoreUrl = "https://github.com/kaylaehman/swaggerbridge",
    SourceImage  = SwaggerBridgeGeneric.Icons,
    SourceTypeImage = SwaggerBridgeGeneric.Icons
];

SwaggerBridgeGeneric.Icons = [
    Icon16 = { Extension.Contents("icons/SwaggerBridge16.png") },
    Icon20 = { Extension.Contents("icons/SwaggerBridge20.png") },
    Icon24 = { Extension.Contents("icons/SwaggerBridge24.png") },
    Icon32 = { Extension.Contents("icons/SwaggerBridge32.png") },
    Icon40 = { Extension.Contents("icons/SwaggerBridge40.png") },
    Icon48 = { Extension.Contents("icons/SwaggerBridge48.png") }
];
