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
        ]),
        optional baseUrl as (type text meta [
            Documentation.FieldCaption = Extension.LoadString("BaseUrlCaption"),
            Documentation.FieldDescription = Extension.LoadString("BaseUrlDescription")
        ])
    ) as table meta [
        Documentation.Name = "SwaggerBridge by KAE Labs"
    ];

[DataSource.Kind = "SwaggerBridgeGeneric", Publish = "SwaggerBridgeGeneric.Publish"]
shared SwaggerBridgeGeneric.Contents =
    Value.ReplaceType(SwaggerBridgeGeneric.ContentsImpl, SwaggerBridgeGeneric.ContentsType);

SwaggerBridgeGeneric.ContentsImpl = (
    swaggerUrl as text,
    optional paginationMode as nullable text,
    optional maxPages as nullable number,
    optional keyLocation as nullable text,
    optional baseUrl as nullable text
) as table =>
    let
        credential = Extension.CurrentCredential(),
        // Without the document yet, a key can only go where the user said, or in Authorization.
        specHeaders = Auth.BuildHeaders(credential, Auth.ResolveStyle(keyLocation, [], credential), []),
        specBinary = SwaggerBridge.FetchSpec(swaggerUrl, specHeaders),
        spec       = SwaggerBridge.ReadSpec(specBinary),
        authStyle  = Auth.ResolveStyle(keyLocation, spec, credential)
    in
        SwaggerBridge.Parse(specBinary, [
            Headers         = Auth.BuildHeaders(credential, authStyle, spec),
            Query           = Auth.BuildQuery(credential, authStyle, spec),
            PaginationMode  = Text.Lower(paginationMode ?? "auto"),
            MaxPages        = maxPages,
            BaseUrlOverride = if baseUrl = null or baseUrl = "" then null else baseUrl,
            SpecUrl         = swaggerUrl
        ]);

SwaggerBridgeGeneric = [
    TestConnection = SwaggerBridge.TestConnection,
    Authentication = [
        Key = [ KeyLabel = Extension.LoadString("KeyLabel") ],
        UsernamePassword = [],
        Anonymous = []
    ],
    Label = Extension.LoadString("DataSourceLabel")
];

SwaggerBridgeGeneric.Publish = [
    Beta = true,
    Category = "Other",
    ButtonText = { Extension.LoadString("ButtonTitle"), Extension.LoadString("ButtonHelp") },
    LearnMoreUrl = "https://github.com/KAE-Labs/SwaggerBridge",
    SourceImage  = SwaggerBridgeGeneric.Icons,
    SourceTypeImage = SwaggerBridgeGeneric.Icons
];

SwaggerBridgeGeneric.Icons = [
    Icon16 = { Extension.Contents("SwaggerBridge16.png") },
    Icon20 = { Extension.Contents("SwaggerBridge20.png") },
    Icon24 = { Extension.Contents("SwaggerBridge24.png") },
    Icon32 = { Extension.Contents("SwaggerBridge32.png") },
    Icon40 = { Extension.Contents("SwaggerBridge40.png") },
    Icon48 = { Extension.Contents("SwaggerBridge48.png") }
];
