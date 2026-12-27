let
// @import-assertions

    // Inline the v3 fixture as a binary literal — tests/fixtures/v3/petstore-minimal.json is documentation.
    specBinary = Text.ToBinary("{""openapi"":""3.0.3"",""info"":{""title"":""Minimal Petstore v3"",""version"":""1.0""},""servers"":[{""url"":""https://petstore3.example.com/v1""}],""paths"":{""/pets"":{""get"":{""operationId"":""listPets"",""summary"":""List all pets"",""parameters"":[{""name"":""limit"",""in"":""query"",""required"":false,""schema"":{""type"":""integer""}}],""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""array"",""items"":{""type"":""object""}}}}}}}},""/pets/{id}"":{""get"":{""operationId"":""getPet"",""parameters"":[{""name"":""id"",""in"":""path"",""required"":true,""schema"":{""type"":""integer""}}],""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""object""}}}}}}}}}"),
    options = [
        Headers = [],
        Query = [],
        BaseUrlOverride = "/fake/",
        PaginationMode = "auto",
        MaxPages = 1,
        SuppressDiagnosticsRow = true,
        IncludeDeprecated = false,
        Web = (url, query, headers) => [ Body = {}, Headers = [] ]
    ],

    nav = SwaggerBridge.Parse(specBinary, options),
    names = Table.Column(nav, "Name"),

    facts = {
        Fact("2 endpoints and the tables folder", 3, Table.RowCount(nav)),
        Fact("listPets present",        true, List.Contains(names, "listPets")),
        Fact("getPet present",          true, List.Contains(names, "getPet"))
    }
in
    #"Facts.Summarize"(facts)
