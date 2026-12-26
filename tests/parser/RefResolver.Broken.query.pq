let
// @import-assertions
    spec = [
        openapi = "3.0.3",
        paths = [
            #"/x" = [ get = [
                operationId = "listX",
                parameters = { [ #"$ref" = "#/components/parameters/Missing" ] },
                responses = [ #"200" = [ #"$ref" = "#/components/responses/AlsoMissing" ] ]
            ] ]
        ]
    ],
    out = Parser.Enumerate(spec, Diagnostics.New()),
    entries = out[Diagnostics][Entries],

    facts = {
        Fact("The endpoint is still listed",  1, List.Count(out[Descriptors])),
        Fact("Each broken ref is reported",   2, List.Count(entries)),
        Fact("Code is endpoint.ref-broken",   "endpoint.ref-broken", entries{0}[Code]),
        Fact("Severity is warning",           "warning", entries{0}[Severity])
    }
in
    #"Facts.Summarize"(facts)
