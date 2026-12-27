let
// @import-assertions

    // Inline the fixture as a binary literal — File.Contents requires credentials in pqtest's
    // hermetic mode and resolves relative paths from the temp dir, not the repo root.
    // The fixture file tests/fixtures/v2/petstore-minimal.json is kept as documentation.
    spec = Text.ToBinary("{""swagger"":""2.0"",""info"":{""title"":""Minimal Petstore"",""version"":""1.0""},""host"":""petstore.example.com"",""basePath"":""/v2"",""schemes"":[""https""],""paths"":{""\/pets"":{""get"":{""operationId"":""listPets"",""summary"":""List all pets"",""produces"":[""application\/json""],""responses"":{""200"":{""description"":""OK"",""schema"":{""type"":""array"",""items"":{""type"":""object"",""properties"":{""id"":{""type"":""integer""},""name"":{""type"":""string""}}}}}}}},""\/pets\/{id}"":{""get"":{""operationId"":""getPet"",""parameters"":[{""name"":""id"",""in"":""path"",""required"":true,""type"":""integer""}],""responses"":{""200"":{""description"":""OK""}}}}}}"),
    nav = SwaggerBridge.Parse(spec, [
        Headers = [],
        Query = [],
        PaginationMode = "auto",
        MaxPages = null,
        SuppressDiagnosticsRow = true
    ]),
    names = Table.Column(nav, "Name"),

    facts = {
        Fact("2 endpoints and the tables folder", 3, Table.RowCount(nav)),
        Fact("listPets present",    true, List.Contains(names, "listPets")),
        Fact("getPet present",      true, List.Contains(names, "getPet"))
    }
in
    #"Facts.Summarize"(facts)
