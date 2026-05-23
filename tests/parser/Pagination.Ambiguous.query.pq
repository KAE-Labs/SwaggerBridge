let
// @import-assertions

    // This endpoint has BOTH a page-pair AND a cursor param. The response is NOT
    // an array, so the high-confidence "page" branch (which requires array response)
    // is not taken. With the ambiguous check prioritised over medium-cursor in the
    // detection ladder, the result is Mode = ambiguous, Confidence = low.
    endpoint = [
        Name = "weirdOne",
        Parameters = {
            [ Name = "page",     In = "query", Required = false, Type = type number ],
            [ Name = "per_page", In = "query", Required = false, Type = type number ],
            [ Name = "cursor",   In = "query", Required = false, Type = type text ]
        },
        ResponseSchema = [ #"type" = "object", properties = [ data = [] ] ]
    ],

    detection = Pagination.Detect(endpoint, [ openapi = "3.0.3" ]),
    pager = Pagination.MakePager(detection[Mode], detection[Config], each [Body = [], Headers = []]),
    invokedErr = try pager(null),

    facts = {
        Fact("Mode is ambiguous",       "ambiguous", detection[Mode]),
        Fact("Confidence is low",       "low",       detection[Confidence]),
        Fact("Pager throws on invocation", true, invokedErr[HasError]),
        Fact("Reason is PaginationAmbiguous",
             "SwaggerBridge.PaginationAmbiguous",
             invokedErr[Error][Reason])
    }
in
    #"Facts.Summarize"(facts)
