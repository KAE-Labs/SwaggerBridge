let
// @import-assertions

    // Inline the v3.1 fixture as a binary literal — tests/fixtures/v3.1/sample.yaml.json is documentation.
    spec = Text.ToBinary("{""openapi"":""3.1.0"",""info"":{""title"":""v3.1 smoke"",""version"":""1.0""},""servers"":[{""url"":""https://example.com/api""}],""paths"":{""/things"":{""get"":{""operationId"":""listThings"",""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""array"",""items"":{""type"":""object""}}}}}}}}}}"),

    nav = SwaggerBridge.Parse(spec, [
        Headers = [], Query = [], BaseUrlOverride = "/fake/",
        PaginationMode = "auto", MaxPages = 1, SuppressDiagnosticsRow = true,
        IncludeDeprecated = false,
        Web = (url, query, headers) => [ Body = {}, Headers = [] ]
    ]),

    facts = {
        Fact("3.1 spec produces 1 endpoint and the tables folder", 2, Table.RowCount(nav)),
        Fact("listThings present",           "listThings", nav{1}[Name])
    }
in
    #"Facts.Summarize"(facts)
