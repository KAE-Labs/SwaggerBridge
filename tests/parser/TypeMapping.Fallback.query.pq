let
// @import-assertions

    r1 = TypeMapping.Map([ #"type" = "totallyMadeUp" ], Diagnostics.New()),
    r2 = TypeMapping.Map([ oneOf = { [#"type"="string"], [#"type"="integer"] } ], Diagnostics.New()),

    facts = {
        Fact("Unknown type emits 1 diagnostic",     1, List.Count(r1[Diagnostics][Entries])),
        Fact("Unknown type code is type.fallback-any","type.fallback-any", r1[Diagnostics][Entries]{0}[Code]),
        Fact("oneOf emits 1 diagnostic",            1, List.Count(r2[Diagnostics][Entries])),
        Fact("oneOf code is type.oneof-collapsed",  "type.oneof-collapsed", r2[Diagnostics][Entries]{0}[Code])
    }
in
    #"Facts.Summarize"(facts)
