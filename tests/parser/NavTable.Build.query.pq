let
// @import-assertions

    descriptors = {
        [ Name = "getUsers", Method = "GET", Path = "/users",
          Parameters = {}, ResponseType = type table,
          Pagination = [Mode = "page", Confidence = "high", Config = []],
          Deprecated = false, Description = "List users",
          OperationId = "getUsers", Invoke = () => #table({"id"}, {{1}, {2}}) ],
        [ Name = "getPosts", Method = "GET", Path = "/posts",
          Parameters = {}, ResponseType = type table,
          Pagination = [Mode = "none", Confidence = "high", Config = []],
          Deprecated = false, Description = "List posts",
          OperationId = "getPosts", Invoke = () => #table({"id","title"}, {{1,"a"}}) ]
    },

    nav = NavTable.Build(descriptors, Diagnostics.New(), [SuppressDiagnosticsRow = true]),

    facts = {
        Fact("Nav table has 2 rows",          2,          Table.RowCount(nav)),
        Fact("First row Name is getUsers",    "getUsers", nav{0}[Name]),
        Fact("First row ItemKind is Function","Function", nav{0}[ItemKind]),
        Fact("getUsers invocation returns a table",
             "table",
             let v = nav{0}[Data]() in if v is table then "table" else "other")
    }
in
    #"Facts.Summarize"(facts)
