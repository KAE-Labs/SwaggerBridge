let
// @import-assertions

    // Inline fixtures as binary literals — File.Contents breaks in pqtest's hermetic (temp-dir) mode.
    // Source files: tests/fixtures/v2/petstore-minimal.json and tests/fixtures/v3/petstore-minimal.json
    v2 = Text.ToBinary("{""swagger"":""2.0"",""info"":{""title"":""Minimal Petstore"",""version"":""1.0""},""host"":""petstore.example.com"",""basePath"":""/v2"",""schemes"":[""https""],""paths"":{""\/pets"":{""get"":{""operationId"":""listPets"",""summary"":""List all pets"",""produces"":[""application\/json""],""responses"":{""200"":{""description"":""OK"",""schema"":{""type"":""array"",""items"":{""type"":""object"",""properties"":{""id"":{""type"":""integer""},""name"":{""type"":""string""}}}}}}}},""\/pets\/{id}"":{""get"":{""operationId"":""getPet"",""parameters"":[{""name"":""id"",""in"":""path"",""required"":true,""type"":""integer""}],""responses"":{""200"":{""description"":""OK""}}}}}}"),
    v3 = Text.ToBinary("{""openapi"":""3.0.3"",""info"":{""title"":""Minimal Petstore v3"",""version"":""1.0""},""servers"":[{""url"":""https://petstore3.example.com/v1""}],""paths"":{""/pets"":{""get"":{""operationId"":""listPets"",""summary"":""List all pets"",""parameters"":[{""name"":""limit"",""in"":""query"",""required"":false,""schema"":{""type"":""integer""}}],""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""array"",""items"":{""type"":""object""}}}}}}}},""/pets/{id}"":{""get"":{""operationId"":""getPet"",""parameters"":[{""name"":""id"",""in"":""path"",""required"":true,""schema"":{""type"":""integer""}}],""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""object""}}}}}}}}}"),

    nav2 = SwaggerBridge.Parse(v2, [SuppressDiagnosticsRow = true, BaseUrlOverride = "/fake/",
                                    Web = (url, query, headers) => [Body = {}, Headers = []]]),
    nav3 = SwaggerBridge.Parse(v3, [SuppressDiagnosticsRow = true, BaseUrlOverride = "/fake/",
                                    Web = (url, query, headers) => [Body = {}, Headers = []]]),

    facts = {
        Fact("v2 produces 2 endpoints and the tables folder", 3, Table.RowCount(nav2)),
        Fact("v3 produces 2 endpoints and the tables folder", 3, Table.RowCount(nav3))
    }
in
    #"Facts.Summarize"(facts)
