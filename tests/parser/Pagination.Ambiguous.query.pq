// @import-assertions
let
    assertions = Expression.Evaluate(Text.FromBinary(File.Contents("tests/parser/_assertions.pq")), #shared),
    Fact = assertions[Fact],
    Summarize = Record.Field(assertions, "Facts.Summarize"),

    endpoint = [
        Name = "weirdOne",
        Parameters = {
            [ Name = "page",     In = "query", Required = false, Type = type number ],
            [ Name = "per_page", In = "query", Required = false, Type = type number ],
            [ Name = "cursor",   In = "query", Required = false, Type = type text ]
        },
        ResponseSchema = [ #"type" = "array", items = [] ]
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
    Summarize(facts)
