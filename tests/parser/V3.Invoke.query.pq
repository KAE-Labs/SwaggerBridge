let
// @import-assertions

    // Inline the v3 fixture as a binary literal — tests/fixtures/v3/petstore-minimal.json is documentation.
    spec = Json.Document(Text.ToBinary("{""openapi"":""3.0.3"",""info"":{""title"":""Minimal Petstore v3"",""version"":""1.0""},""servers"":[{""url"":""https://petstore3.example.com/v1""}],""paths"":{""/pets"":{""get"":{""operationId"":""listPets"",""summary"":""List all pets"",""parameters"":[{""name"":""limit"",""in"":""query"",""required"":false,""schema"":{""type"":""integer""}}],""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""array"",""items"":{""type"":""object""}}}}}}}},""/pets/{id}"":{""get"":{""operationId"":""getPet"",""parameters"":[{""name"":""id"",""in"":""path"",""required"":true,""schema"":{""type"":""integer""}}],""responses"":{""200"":{""description"":""OK"",""content"":{""application/json"":{""schema"":{""type"":""object""}}}}}}}}}")),
    diags = Diagnostics.New(),

    // Fake transport: records the args it was called with and returns canned bodies
    fakeBodies = [
        #"/pets" = { [ id = 1, name = "Rex" ], [ id = 2, name = "Felix" ] },
        #"/pets/1" = [ id = 1, name = "Rex" ]
    ],
    fakeWeb = (url as text, overrides as record) =>
        [
            Body    = Record.FieldOrDefault(fakeBodies, url, null),
            Headers = []
        ],

    enumerated = Parser.V3.Enumerate(spec, diags),
    descriptors = Parser.V3.AttachInvoke(enumerated[Descriptors], spec, [
        BaseUrl = "/",
        Web = fakeWeb,
        PaginationMode = "auto",
        MaxPages = null,
        PaginationOverrides = []
    ]),

    listPetsDesc = List.First(List.Select(descriptors, each _[Name] = "listPets")),
    invoked = listPetsDesc[Invoke](),

    facts = {
        Fact("listPets returns a table",       true, invoked is table),
        Fact("listPets returns 2 rows",        2,    Table.RowCount(invoked)),
        Fact("listPets row 1 name is Rex",     "Rex",invoked{0}[name])
    }
in
    #"Facts.Summarize"(facts)
