let
// @import-assertions

    spec = [
        openapi = "3.0.3",
        paths = [],
        components = [
            schemas = [
                Wrap = [ #"$ref" = "#/components/schemas/DoesNotExist" ]
            ]
        ]
    ],

    out = RefResolver.ResolveAll(spec),

    facts = {
        Fact("Broken ref emits 1 diagnostic", 1, List.Count(out[Diagnostics][Entries])),
        Fact("Code is endpoint.ref-broken",   "endpoint.ref-broken", out[Diagnostics][Entries]{0}[Code]),
        Fact("Severity is warning",           "warning",             out[Diagnostics][Entries]{0}[Severity]),
        Fact("Wrap becomes #type=any placeholder",
             "any",
             out[Resolved][components][schemas][Wrap][#"type"])
    }
in
    #"Facts.Summarize"(facts)
