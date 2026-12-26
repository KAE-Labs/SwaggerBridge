let
// @import-assertions
    p = (names) => List.Transform(names, each [ Name = _, In = "query", Required = false, Type = type text ]),
    arr = [ #"type" = "array" ],
    detect = (names, properties) => Pagination.Detect(
        [ Name = "x", Parameters = p(names), ResponseSchema = [ #"type" = "object", properties = properties ] ], []),

    obj = (properties) => [ #"type" = "object", properties = properties ],
    // One page of a response body, read without paging.
    read = (body) => Pagination.MakePager("none", [], (query, url) => [ Body = body, Headers = [] ])(null),

    facts = {
        Fact("Rows inside a wrapper object", "offset", detect({ "offset", "rows" }, [ status = [], message = obj([ total = [], items = arr ]) ])[Mode]),
        Fact("Cursor inside a wrapper object", "next_cursor", detect({ "cursor" }, [ data = obj([ items = arr, next_cursor = [] ]) ])[Config][CursorField]),
        Fact("Wrapped rows are read", 2, Table.RowCount(read([ status = "ok", message = [ items = { [ a = 1 ], [ a = 2 ] } ] ]))),
        Fact("A wrapped record with an id stays whole", { "data" }, Table.ColumnNames(read([ data = [ id = 1, items = { [ a = 1 ], [ a = 2 ] } ] ]))),
        Fact("A record with an id isn't unwrapped", { "id", "data" }, Table.ColumnNames(read([ id = 1, data = [ items = { [ a = 1 ], [ a = 2 ] } ] ]))),
        Fact("An unknown wrapper stays whole", { "order" }, Table.ColumnNames(read([ order = [ items = { [ a = 1 ], [ a = 2 ] } ] ]))),
        Fact("Page parameters with wrapped rows", "page", detect({ "page", "per_page" }, [ total_count = [], workflow_runs = arr ])[Mode]),
        Fact("Offset parameters with wrapped rows", "offset", detect({ "offset", "limit" }, [ count = [], next = [], results = arr ])[Mode]),
        Fact("A record with a list is not a page", "none", detect({}, [ id = [], items = arr ])[Mode]),
        Fact("Google-style token", "pageToken", detect({ "pageToken" }, [ items = arr, nextPageToken = [] ])[Config][CursorParam]),
        Fact("Page size respects the declared maximum", 30, Pagination.ConfigFor("page", [ Parameters = {
            [ Name = "page", Default = 0 ], [ Name = "per_page", Maximum = 30 ] } ])[Config][PageSize]),
        Fact("Zero-based paging from the declared default", 0, Pagination.ConfigFor("page", [ Parameters = {
            [ Name = "page", Default = 0 ], [ Name = "per_page" ] } ])[Config][Start]),
        Fact("Chosen mode falls back when the endpoint can't page", "none", Pagination.ConfigFor("page", [ Parameters = {} ])[Mode])
    }
in
    #"Facts.Summarize"(facts)
