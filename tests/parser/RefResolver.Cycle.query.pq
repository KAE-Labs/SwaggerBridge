let
// @import-assertions
    // Schemas that contain themselves are normal (a category with a parent category).
    // A ref that only points back to itself is a mistake in the document.
    spec = [
        openapi = "3.0.3",
        paths = [
            #"/tree" = [ get = [ operationId = "listTree", responses = [ #"200" = [ content = [
                #"application/json" = [ schema = [ #"$ref" = "#/components/schemas/Node" ] ] ] ] ] ] ]
        ],
        components = [ schemas = [
            Node = [ #"type" = "object", properties = [ parent = [ #"$ref" = "#/components/schemas/Node" ] ] ],
            Loop = [ #"$ref" = "#/components/schemas/Loop" ]
        ] ]
    ],
    out = Parser.Enumerate(spec, Diagnostics.New()),
    schema = out[Descriptors]{0}[ResponseSchema],

    facts = {
        Fact("Recursive schema resolves",       "object", schema[#"type"]),
        Fact("Its child resolves one level",    "object", schema[properties][parent][#"type"]),
        Fact("Self-referencing ref is broken",  "#/components/schemas/Loop",
             RefResolver.Deref([ #"$ref" = "#/components/schemas/Loop" ], spec, null)[Broken])
    }
in
    #"Facts.Summarize"(facts)
