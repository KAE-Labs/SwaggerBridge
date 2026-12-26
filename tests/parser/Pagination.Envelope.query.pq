let
// @import-assertions
    p = (names) => List.Transform(names, each [ Name = _, In = "query", Required = false, Type = type text ]),
    arr = [ #"type" = "array" ],
    detect = (names, properties) => Pagination.Detect(
        [ Name = "x", Parameters = p(names), ResponseSchema = [ #"type" = "object", properties = properties ] ], []),

    facts = {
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
