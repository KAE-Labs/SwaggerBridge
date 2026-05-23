let
// @import-assertions

    bag = Diagnostics.Add(
            Diagnostics.Add(Diagnostics.New(), "info", "getX", "endpoint.no-operation-id", "msg1", null),
            "warning", "getY", "endpoint.ref-broken", "msg2", [Ref = "#/a"]),

    t = Diagnostics.ToSentinelTable(bag),
    cols = Table.ColumnNames(t),

    facts = {
        Fact("Sentinel table has 2 rows", 2, Table.RowCount(t)),
        Fact("Column 1 is Severity", "Severity", cols{0}),
        Fact("Column 2 is Endpoint", "Endpoint", cols{1}),
        Fact("Column 3 is Code",     "Code",     cols{2}),
        Fact("Column 4 is Message",  "Message",  cols{3}),
        Fact("Column 5 is Details",  "Details",  cols{4}),
        Fact("Row 2 code is endpoint.ref-broken", "endpoint.ref-broken", t{1}[Code])
    }
in
    #"Facts.Summarize"(facts)