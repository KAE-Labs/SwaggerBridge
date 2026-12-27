// credential: Anonymous http://localhost:8099/specs/
let
// @import-assertions
    nav = SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/main.json"),
    call = (name) => nav{[Name = name]}[Data](),
    echo = nav{[Name = "echo"]}[Data],
    // Required first (id, kind), then optional: flag, since, tags, csv, X-Version
    full = echo("a/b c", "a", true, #date(2026, 1, 31), {"x", "y&z"}, {"p", "q"}, "7"){0},
    err = (f) => let r = try Table.RowCount(f()) in if r[HasError] then r[Error][Message] else "no error",
    yaml = SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/openapi.yaml"),
    nav2 = SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/v2.json"),
    overridden = SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/main.json", null, null, null, "http://localhost:8099/nowhere"),

    facts = {
        Fact("argument order",                  {"id", "kind", "flag", "since", "tags", "csv", "X-Version"}, Record.FieldNames(Type.FunctionParameters(Value.Type(echo)))),
        Fact("enum becomes a dropdown",         {"a", "b"}, Value.Metadata(Type.FunctionParameters(Value.Type(echo))[kind])[Documentation.AllowedValues]),
        Fact("paging position is not an argument", {"per_page"}, Record.FieldNames(Type.FunctionParameters(Value.Type(nav{[Name = "listPage"]}[Data])))),
        Fact("path value is encoded once",      "a/b c", full[id]),
        Fact("query values",                    true, Text.EndsWith(full[rawUrl], "?flag=true&since=2026-01-31&tags=x&tags=y%26z&csv=p%2Cq&kind=a")),
        Fact("header value",                    "7", full[version]),
        Fact("asks for JSON",                   "application/json", full[accept]),
        Fact("optional arguments can be left out", true, Text.EndsWith(echo("1", "b"){0}[rawUrl], "/api/echo/1?kind=b")),
        // Power BI Desktop passes "" for the text boxes left blank in the form.
        Fact("blank optional arguments are left out", true, let r = echo("1", "b", null, null, "", "", ""){0} in Text.EndsWith(r[rawUrl], "/api/echo/1?kind=b") and r[version]? = null),
        Fact("missing required argument is named", true, Text.Contains(err(() => echo("1", null)), "kind")),
        Fact("columns absent from the first row are kept", {"id", "extra"}, Table.ColumnNames(call("listSparse"))),
        Fact("a record containing a list stays whole", {"id", "items"}, Table.ColumnNames(call("getOrder"))),
        Fact("empty response",                  0, Table.RowCount(call("getEmpty"))),
        Fact("API error message is shown",      true, Text.Contains(err(() => call("getBad")), "limit is too large")),
        Fact("non-JSON response is explained",  true, Text.Contains(err(() => call("getText")), "didn't return JSON")),
        Fact("base URL can be overridden",      true, Text.Contains(err(() => overridden{[Name = "listSparse"]}[Data]()), "404")),
        Fact("2.0: pages",                      45, Table.RowCount(nav2{[Name = "listPage"]}[Data]())),
        Fact("2.0: arrays are comma-separated", true, Text.EndsWith(nav2{[Name = "echo"]}[Data]("1", {"p", "q"}){0}[rawUrl], "?csv=p%2Cq")),
        Fact("YAML: pages",                     45, Table.RowCount(yaml{[Name = "listPage"]}[Data]())),
        Fact("YAML: types from another YAML file", "Int64.Type", Table.Schema(yaml{[Name = "listPage"]}[Data]()){[Name = "id"]}[TypeName]),
        Fact("broken YAML names the line",      true, Text.Contains(err(() => SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/broken.yaml")), "line 4")),
        Fact("a web page is explained",         true, Text.Contains(err(() => SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/page.html")), "not of the documentation page"))
    }
in
    #"Facts.Summarize"(facts)
