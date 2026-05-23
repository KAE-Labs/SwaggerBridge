let
// @import-assertions

    // Inline spec — mirrors tests/fixtures/v3/petstore-minimal.json (kept as documentation).
    // File.Contents() can't be used here because tools/lib/test.ps1 writes the query
    // to a temp directory, so relative paths break.
    spec = [
        openapi = "3.0.3",
        info    = [ title = "Minimal Petstore v3", version = "1.0" ],
        servers = { [ url = "https://petstore3.example.com/v1" ] },
        paths   = [
            #"/pets" = [
                get = [
                    operationId = "listPets",
                    summary     = "List all pets",
                    parameters  = {
                        [ name = "limit", #"in" = "query", required = false, schema = [ #"type" = "integer" ] ]
                    },
                    responses   = [
                        #"200" = [
                            description = "OK",
                            content     = [
                                #"application/json" = [
                                    schema = [ #"type" = "array", items = [ #"type" = "object" ] ]
                                ]
                            ]
                        ]
                    ]
                ]
            ],
            #"/pets/{id}" = [
                get = [
                    operationId = "getPet",
                    parameters  = {
                        [ name = "id", #"in" = "path", required = true, schema = [ #"type" = "integer" ] ]
                    },
                    responses   = [
                        #"200" = [
                            description = "OK",
                            content     = [
                                #"application/json" = [ schema = [ #"type" = "object" ] ]
                            ]
                        ]
                    ]
                ]
            ]
        ]
    ],

    result = Parser.V3.Enumerate(spec, Diagnostics.New()),
    descriptors = result[Descriptors],
    names = List.Transform(descriptors, each [Name]),
    paths = List.Transform(descriptors, each [Path]),

    facts = {
        Fact("2 endpoints enumerated", 2, List.Count(descriptors)),
        Fact("listPets present",       true, List.Contains(names, "listPets")),
        Fact("getPet present",         true, List.Contains(names, "getPet")),
        Fact("Path /pets present",     true, List.Contains(paths, "/pets")),
        Fact("Path /pets/{id} present",true, List.Contains(paths, "/pets/{id}"))
    }
in
    #"Facts.Summarize"(facts)
