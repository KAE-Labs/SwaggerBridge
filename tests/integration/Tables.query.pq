// credential: Anonymous http://localhost:8099/specs/
let
// @import-assertions
    connect = (max) => SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/main.json", null, max),
    nav = connect(null),
    tables = nav{[Name = "Ready-to-load tables"]}[Data],
    get = (name) => tables{[Name = name]}[Data],
    names = tables[Name],

    facts = {
        Fact("loads every page",               45, Table.RowCount(get("listPage"))),
        Fact("same rows as the function",      true, get("listTyped") = nav{[Name = "listTyped"]}[Data]()),
        Fact("columns are typed",              "Int64.Type", Table.Schema(get("listPage")){[Name = "id"]}[TypeName]),
        Fact("needs an argument: not a table", false, List.Contains(names, "echo")),
        Fact("needs a paging mode: not a table", false, List.Contains(names, "listAmbiguous")),
        Fact("functions are still there",      true, nav{[Name = "listPage"]}[Data] is function),
        Fact("max pages is respected",         40, Table.RowCount(connect(2){[Name = "Ready-to-load tables"]}[Data]{[Name = "listLink"]}[Data])),
        // The second page of this endpoint is an error, so reading past the first one would fail.
        Fact("a preview reads only the pages it needs", 10, Table.RowCount(Table.FirstN(get("listFailsLater"), 10))),
        Fact("a preview can span pages",       30, List.Count(List.Distinct(Table.FirstN(get("listPage"), 30)[id]))),
        Fact("a full load doesn't hide the error", true, (try Table.RowCount(get("listFailsLater")))[HasError]),
        Fact("a documented column the API leaves out is empty", {null, null}, get("listSparse")[name]),
        Fact("an undocumented column on the first page is kept", {null, "x"}, get("listSparse")[extra]),
        Fact("a later value of the wrong type is an error, not a changed value", true, (try get("listDrifts"){1}[id])[HasError]),
        Fact("the function leaves that column alone", {1, 2.5}, nav{[Name = "listDrifts"]}[Data]()[id]),
        Fact("steps after the table work",     {45}, Table.SelectRows(get("listLink"), each [id] > 44)[id])
    }
in
    #"Facts.Summarize"(facts)
