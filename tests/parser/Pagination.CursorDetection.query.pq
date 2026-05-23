// @import-assertions
let
    assertions = Expression.Evaluate(Text.FromBinary(File.Contents("tests/parser/_assertions.pq")), #shared),
    Fact = assertions[Fact],
    Summarize = Record.Field(assertions, "Facts.Summarize"),

    endpointHigh = [
        Name = "listCharges",
        Parameters = { [ Name = "starting_after", In = "query", Required = false, Type = type text ] },
        ResponseSchema = [ #"type" = "object", properties = [ data = [], has_more = [] ] ]
    ],
    endpointMedium = [
        Name = "listCharges",
        Parameters = { [ Name = "cursor", In = "query", Required = false, Type = type text ] },
        ResponseSchema = [ #"type" = "object", properties = [ data = [] ] ]
    ],

    high   = Pagination.Detect(endpointHigh,   [ openapi = "3.0.3" ]),
    medium = Pagination.Detect(endpointMedium, [ openapi = "3.0.3" ]),

    facts = {
        Fact("High-confidence cursor mode",        "cursor", high[Mode]),
        Fact("High-confidence is 'high'",          "high",   high[Confidence]),
        Fact("Cursor param is starting_after",     "starting_after", high[Config][CursorParam]),
        Fact("Cursor response field is has_more",  "has_more",       high[Config][CursorField]),
        Fact("Medium-confidence cursor",           "cursor", medium[Mode]),
        Fact("Medium-confidence is 'medium'",      "medium", medium[Confidence])
    }
in
    Summarize(facts)
