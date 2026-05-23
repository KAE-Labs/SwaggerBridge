let
// @import-assertions

    bag0 = Diagnostics.New(),
    bag1 = Diagnostics.Add(bag0, "info",    null, "endpoint.no-operation-id", "fell back to path-derived name", null),
    bag2 = Diagnostics.Add(bag1, "warning", "getThing", "endpoint.ref-broken", "$ref didn't resolve", [Ref = "#/components/schemas/Missing"]),

    facts = {
        Fact("New() returns empty list",            0, List.Count(bag0[Entries])),
        Fact("Add() appends entries",               2, List.Count(bag2[Entries])),
        Fact("entry[0] severity is info",           "info",    bag2[Entries]{0}[Severity]),
        Fact("entry[1] severity is warning",        "warning", bag2[Entries]{1}[Severity]),
        Fact("entry[1] endpoint is getThing",       "getThing",bag2[Entries]{1}[Endpoint]),
        Fact("entry[1] code is endpoint.ref-broken","endpoint.ref-broken", bag2[Entries]{1}[Code]),
        Fact("HasWarnings() true when any warning", true,  Diagnostics.HasWarnings(bag2)),
        Fact("HasWarnings() false with info only",  false, Diagnostics.HasWarnings(bag1))
    }
in
    #"Facts.Summarize"(facts)