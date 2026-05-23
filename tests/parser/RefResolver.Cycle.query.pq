let
// @import-assertions

    spec = [
        openapi = "3.0.3",
        paths = [],
        components = [
            schemas = [
                A = [ #"type" = "object", properties = [ b = [ #"$ref" = "#/components/schemas/B" ] ] ],
                B = [ #"type" = "object", properties = [ a = [ #"$ref" = "#/components/schemas/A" ] ] ]
            ]
        ]
    ],

    out = RefResolver.ResolveAll(spec),
    aResolved = out[Resolved][components][schemas][A],
    bInsideA  = aResolved[properties][b],
    aInsideBInsideA = bInsideA[properties][a],

    facts = {
        Fact("A is an object",                 "object", aResolved[#"type"]),
        Fact("A.b dereferences to B (object)", "object", bInsideA[#"type"]),
        Fact("A.b.a hits the cycle and becomes record placeholder",
             "record",
             aInsideBInsideA[#"type"])
    }
in
    #"Facts.Summarize"(facts)
