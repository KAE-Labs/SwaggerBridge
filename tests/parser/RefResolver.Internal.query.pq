let
// @import-assertions
    doc = [
        components = [
            schemas = [
                Pet   = [ #"type" = "object" ],
                Alias = [ #"$ref" = "#/components/schemas/Pet" ],
                #"a/b c" = [ #"type" = "string" ]
            ]
        ]
    ],
    ref = (p) => RefResolver.Deref([ #"$ref" = p ], doc, null),

    facts = {
        Fact("Follows a ref",                 "object", ref("#/components/schemas/Pet")[Value][#"type"]),
        Fact("Follows a ref to a ref",        "object", ref("#/components/schemas/Alias")[Value][#"type"]),
        Fact("Decodes ~1 and %20 in pointers","string", ref("#/components/schemas/a~1b%20c")[Value][#"type"]),
        Fact("Leaves other nodes alone",      5,        RefResolver.Deref([ x = 5 ], doc, null)[Value][x]),
        Fact("Nothing reported broken",       null,     ref("#/components/schemas/Pet")[Broken])
    }
in
    #"Facts.Summarize"(facts)
