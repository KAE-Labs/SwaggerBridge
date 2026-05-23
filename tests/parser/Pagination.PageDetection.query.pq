// @import-assertions
let
    assertions = Expression.Evaluate(Text.FromBinary(File.Contents("tests/parser/_assertions.pq")), #shared),
    Fact = assertions[Fact],
    Summarize = Record.Field(assertions, "Facts.Summarize"),

    endpoint = [
        Name = "listUsers",
        Parameters = {
            [ Name = "page",     In = "query", Required = false, Type = type number ],
            [ Name = "per_page", In = "query", Required = false, Type = type number ]
        },
        ResponseSchema = [ #"type" = "array", items = [ #"type" = "object" ] ]
    ],

    out = Pagination.Detect(endpoint, [ openapi = "3.0.3", paths = [] ]),

    facts = {
        Fact("Mode is page",            "page", out[Mode]),
        Fact("Confidence is high",      "high", out[Confidence]),
        Fact("Config.Param is page",    "page", out[Config][Param]),
        Fact("Config.SizeParam is per_page", "per_page", out[Config][SizeParam])
    }
in
    Summarize(facts)
