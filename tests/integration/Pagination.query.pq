// credential: Anonymous http://localhost:8099/specs/
let
// @import-assertions
    connect = (mode, max) => SwaggerBridgeGeneric.Contents("http://localhost:8099/specs/main.json", mode, max),
    auto = connect(null, null),
    call = (nav, name) => nav{[Name = name]}[Data](),
    ids = (t) => List.Count(List.Distinct(t[id])),
    err = (name) => let r = try Table.RowCount(call(auto, name)) in if r[HasError] then r[Error][Message] else "no error",

    facts = {
        Fact("page: all 45 rows though the API caps pages at 20", 45, ids(call(auto, "listPage"))),
        Fact("offset: all 45 rows despite the cap",  45, ids(call(auto, "listOffset"))),
        Fact("cursor: token in the body",            45, ids(call(auto, "listCursor"))),
        Fact("cursor: has_more plus last id",        45, ids(call(auto, "listStripe"))),
        Fact("Link header, not declared in the document", 45, ids(call(auto, "listLink"))),
        Fact("next URL in the body",                 45, ids(call(auto, "listNextBody"))),
        Fact("offset: rows inside a wrapper object", 45, ids(call(auto, "listWrapped"))),
        Fact("next URL inside a wrapper object",     45, ids(call(auto, "listWrappedNext"))),
        Fact("no duplicated rows",                   45, Table.RowCount(call(auto, "listPage"))),
        Fact("an API that ignores page stops",       20, Table.RowCount(call(auto, "listIgnoresPage"))),
        Fact("max pages is respected",               40, Table.RowCount(call(connect(null, 2), "listLink"))),
        Fact("mode None makes one request",          20, Table.RowCount(call(connect("None", null), "listLink"))),
        Fact("mode Page skips endpoints that don't page", 2, Table.RowCount(call(connect("Page", null), "listSparse"))),
        Fact("next link to another host is refused", true, Text.Contains(err("listEvilLink"), "different host")),
        Fact("ambiguous endpoint explains itself",   true, Text.Contains(err("listAmbiguous"), "Choose a Pagination mode")),
        Fact("ambiguous endpoint is in diagnostics", "pagination.ambiguous", auto{[Name = "!_Diagnostics"]}[Data]{[Endpoint = "listAmbiguous"]}[Code])
    }
in
    #"Facts.Summarize"(facts)
