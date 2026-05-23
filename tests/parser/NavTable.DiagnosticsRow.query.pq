let
// @import-assertions

    descriptors = {
        [ Name = "getUsers", Method = "GET", Path = "/users",
          Parameters = {}, ResponseType = type table,
          Pagination = [Mode = "none", Confidence = "high", Config = []],
          Deprecated = false, Description = "", OperationId = "getUsers",
          Invoke = () => #table({}, {}) ]
    },

    diags = Diagnostics.Add(Diagnostics.New(), "warning", "getUsers", "endpoint.ref-broken", "msg", null),

    navWith    = NavTable.Build(descriptors, diags, [SuppressDiagnosticsRow = false]),
    navWithout = NavTable.Build(descriptors, diags, [SuppressDiagnosticsRow = true]),

    facts = {
        Fact("Diagnostics row present when warnings + not suppressed",
             "!_Diagnostics", navWith{0}[Name]),
        Fact("Endpoint follows diagnostics row",
             "getUsers", navWith{1}[Name]),
        Fact("Row count is 2 with diagnostics row",
             2, Table.RowCount(navWith)),
        Fact("Diagnostics row suppressed",
             "getUsers", navWithout{0}[Name]),
        Fact("Row count is 1 without diagnostics row",
             1, Table.RowCount(navWithout))
    }
in
    #"Facts.Summarize"(facts)
