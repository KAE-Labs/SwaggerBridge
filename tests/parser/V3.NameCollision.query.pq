let
// @import-assertions

    spec = [
        openapi = "3.0.3",
        paths = [
            #"/x" = [ get = [ operationId = "listX", responses = [#"200" = []] ] ],
            #"/y" = [ get = [ operationId = "listX", responses = [#"200" = []] ] ]
        ]
    ],

    result = Parser.V3.Enumerate(spec, Diagnostics.New()),
    names = List.Transform(result[Descriptors], each [Name]),

    facts = {
        Fact("First listX remains",       true, List.Contains(names, "listX")),
        Fact("Second listX gets suffix",  true, List.Contains(names, "listX2")),
        Fact("Diagnostic emitted",        true, List.AnyTrue(List.Transform(result[Diagnostics][Entries], each _[Code] = "endpoint.name-collision")))
    }
in
    #"Facts.Summarize"(facts)
