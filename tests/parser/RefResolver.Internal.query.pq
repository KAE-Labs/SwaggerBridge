let
// @import-assertions

    spec = [
        openapi = "3.0.3",
        paths = [],
        components = [
            schemas = [
                Pet  = [ #"type" = "object", properties = [ name = [ #"type" = "text" ] ] ],
                Wrap = [ #"$ref" = "#/components/schemas/Pet" ]
            ]
        ]
    ],

    out      = RefResolver.ResolveAll(spec),
    resolved = out[Resolved],
    diags    = out[Diagnostics],

    facts = {
        Fact("Pet resolves to its inline shape",
             "object",
             resolved[components][schemas][Pet][#"type"]),
        Fact("Wrap is dereferenced to Pet shape",
             "object",
             resolved[components][schemas][Wrap][#"type"]),
        Fact("Wrap retains Pet's properties",
             "text",
             resolved[components][schemas][Wrap][properties][name][#"type"]),
        Fact("No diagnostics for valid internal refs",
             0,
             List.Count(diags[Entries]))
    }
in
    #"Facts.Summarize"(facts)
